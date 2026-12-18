import 'package:flutter/material.dart';
import '../services/api_client.dart';

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({
    super.key,
    required this.privacyMode,
    required this.onPrivacyModeChanged,
    required this.apiClient,
    required this.isAuthenticated,
    required this.onLoggedOut,
  });

  final String privacyMode;
  final ValueChanged<String> onPrivacyModeChanged;
  final ApiClient apiClient;
  final bool isAuthenticated;
  final VoidCallback onLoggedOut;

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  List<Map<String, dynamic>> _safeZones = [
    {'zone_id': 'demo-home', 'label': 'Ev', 'radius_meters': 300},
  ];

  @override
  void initState() {
    super.initState();
    if (widget.isAuthenticated) {
      _loadSafeZones();
    }
  }

  Future<void> _loadSafeZones() async {
    try {
      final res = await widget.apiClient.get('/api/privacy/safe-zones');
      final list = (res['safeZones'] as List<dynamic>?) ?? [];
      if (!mounted) return;
      setState(() => _safeZones = list.cast<Map<String, dynamic>>());
    } catch (_) {}
  }

  Future<void> _addSafeZone() async {
    final labelCtrl = TextEditingController(text: 'Okul');
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Güvenli Bölge Ekle'),
        content: TextField(
          controller: labelCtrl,
          decoration: const InputDecoration(
            labelText: 'Bölge Adı (örn. Ev, Okul)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, labelCtrl.text.trim()),
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
    labelCtrl.dispose();
    if (label == null || label.isEmpty) return;

    if (widget.isAuthenticated) {
      try {
        await widget.apiClient.post('/api/privacy/safe-zones', {
          'label': label,
          'lat': 41.0082,
          'lng': 28.9784,
          'radiusMeters': 300,
        });
        await _loadSafeZones();
      } catch (_) {}
    } else {
      setState(() {
        _safeZones.add({
          'zone_id': 'demo-${DateTime.now().millisecondsSinceEpoch}',
          'label': label,
          'radius_meters': 300,
        });
      });
    }
  }

  Future<void> _deleteSafeZone(String zoneId) async {
    if (widget.isAuthenticated) {
      try {
        await widget.apiClient.delete('/api/privacy/safe-zones/$zoneId');
        await _loadSafeZones();
      } catch (_) {}
    } else {
      setState(() => _safeZones.removeWhere((z) => z['zone_id'] == zoneId));
    }
  }

  Future<void> _updatePrivacy(String mode) async {
    widget.onPrivacyModeChanged(mode);
    if (!widget.isAuthenticated) return;
    try {
      final res = await widget.apiClient.patch('/api/auth/privacy', {'privacyMode': mode});
      final user = res['user'] as Map<String, dynamic>?;
      final effective = user?['privacy_mode'] as String?;
      if (effective != null && effective != mode) {
        widget.onPrivacyModeChanged(effective);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '18 yaş altı güvenlik kuralı nedeniyle görünürlük Arkadaşlar olarak ayarlandı.',
              ),
            ),
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hesabı ve Verileri Sil'),
        content: const Text(
          'KVKK/GDPR kapsamında hesabınız ve tüm konum/oyun verileriniz kalıcı olarak silinecektir. Devam edilsin mi?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kalıcı Olarak Sil'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    if (widget.isAuthenticated) {
      try {
        await widget.apiClient.delete('/api/auth/me');
      } catch (_) {}
    }
    widget.onLoggedOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Gizlilik & Güvenlik Merkezi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            title: const Text('Hayalet Modu'),
            subtitle: const Text('Tek dokunuşla haritada tamamen görünmez ol'),
            value: widget.privacyMode == 'ghost',
            onChanged: (isGhost) => _updatePrivacy(isGhost ? 'ghost' : 'friends'),
          ),
          const Divider(height: 24),
          const Text(
            'Görünürlük Katmanı',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'public', label: Text('Herkes')),
              ButtonSegment(value: 'friends', label: Text('Arkadaşlar')),
              ButtonSegment(value: 'ghost', label: Text('Kapalı')),
            ],
            selected: {widget.privacyMode},
            onSelectionChanged: (selection) => _updatePrivacy(selection.first),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Güvenli Bölgeler (Geofencing)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              TextButton.icon(
                onPressed: _addSafeZone,
                icon: const Icon(Icons.add_location_alt, size: 18),
                label: const Text('Ekle'),
              ),
            ],
          ),
          ..._safeZones.map((zone) {
            final zoneId = (zone['zone_id'] as String?) ?? '';
            final label = (zone['label'] as String?) ?? 'Bölge';
            final radius = (zone['radius_meters'] as int?) ?? 300;
            return Card(
              child: ListTile(
                leading: const Icon(Icons.home_outlined),
                title: Text(label),
                subtitle: Text('$radius m yarıçapında konum otomatik duraklatılır'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _deleteSafeZone(zoneId),
                ),
              ),
            );
          }),
          const SizedBox(height: 16),
          const Card(
            child: ListTile(
              leading: Icon(Icons.shield_outlined),
              title: Text('Konum Bulanıklaştırma Aktif'),
              subtitle: Text(
                'Koordinatlarınız sunucu tarafında ~600m yarıçaplı geohash hücrelerine yuvarlanır. Oturum kapandığında anlık konum silinir.',
              ),
            ),
          ),
          if (widget.isAuthenticated) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.delete_forever),
              label: const Text('Hesabı ve Tüm Verileri Sil (KVKK/GDPR)'),
              onPressed: _deleteAccount,
            ),
          ],
        ],
      ),
    );
  }
}
