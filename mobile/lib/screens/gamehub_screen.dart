import 'package:flutter/material.dart';
import '../models/game_item.dart';
import '../services/api_client.dart';
import '../services/native_game_bridge.dart';

class GameHubScreen extends StatefulWidget {
  const GameHubScreen({
    super.key,
    required this.apiClient,
    required this.nativeBridge,
    required this.isAuthenticated,
    required this.onOpenAuth,
  });

  final ApiClient apiClient;
  final NativeGameBridge nativeBridge;
  final bool isAuthenticated;
  final VoidCallback onOpenAuth;

  @override
  State<GameHubScreen> createState() => _GameHubScreenState();
}

class _GameHubScreenState extends State<GameHubScreen> {
  String _selectedGenre = 'Tümü';
  String _searchQuery = '';
  bool _scanning = false;
  String? _activeGameTitle;

  List<GameItem> _installedGames = const [
    GameItem(
      id: '1',
      packageName: 'com.riotgames.league.wildrift',
      title: 'League of Legends: Wild Rift',
      genre: 'MOBA',
      totalPlaytimeMinutes: 420,
      lastPlayedLabel: '2 saat önce',
    ),
    GameItem(
      id: '2',
      packageName: 'com.supercell.brawlstars',
      title: 'Brawl Stars',
      genre: 'Action',
      totalPlaytimeMinutes: 195,
      lastPlayedLabel: 'Dün',
    ),
    GameItem(
      id: '3',
      packageName: 'com.tencent.ig',
      title: 'PUBG MOBILE',
      genre: 'Battle Royale',
      totalPlaytimeMinutes: 640,
      lastPlayedLabel: '3 gün önce',
    ),
    GameItem(
      id: '4',
      packageName: 'com.innersloth.spacemafia',
      title: 'Among Us',
      genre: 'Party',
      totalPlaytimeMinutes: 85,
      lastPlayedLabel: 'Geçen hafta',
    ),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.isAuthenticated) {
      _loadRemoteLibrary();
    }
  }

  Future<void> _loadRemoteLibrary() async {
    try {
      final res = await widget.apiClient.get('/api/games/library');
      final list = (res['library'] as List<dynamic>?) ?? [];
      if (!mounted || list.isEmpty) return;
      setState(() {
        _installedGames = list.map((item) {
          final m = item as Map<String, dynamic>;
          return GameItem(
            id: m['game_id'] as String,
            packageName: m['package_name'] as String,
            title: m['title'] as String,
            genre: (m['genre'] as String?) ?? 'Other',
            totalPlaytimeMinutes: ((m['total_playtime'] as int?) ?? 0) ~/ 60,
            lastPlayedLabel: m['last_played_at'] != null ? 'Son oynanan' : null,
          );
        }).toList();
      });
    } catch (_) {
      // Keep local list on offline/error
    }
  }

  Future<void> _scanAndSyncGames() async {
    setState(() => _scanning = true);
    try {
      final scanned = await widget.nativeBridge.getInstalledGames();
      if (scanned.isNotEmpty) {
        if (widget.isAuthenticated) {
          await widget.apiClient.post('/api/games/library/sync', {
            'games': scanned
                .map((g) => {'packageName': g.packageName, 'title': g.title})
                .toList(),
          });
          await _loadRemoteLibrary();
        } else {
          setState(() {
            _installedGames = scanned
                .map(
                  (g) => GameItem(
                    id: g.packageName,
                    packageName: g.packageName,
                    title: g.title,
                    genre: 'Other',
                    totalPlaytimeMinutes: 0,
                  ),
                )
                .toList();
          });
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            scanned.isEmpty
                ? 'Cihaz taraması tamamlandı (örnek kütüphane gösteriliyor).'
                : '${scanned.length} kurulu oyun algılandı.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _launchGame(GameItem game) async {
    final launchedNatively = await widget.nativeBridge.launchGame(game.packageName);
    String sessionNote = '';
    if (widget.isAuthenticated) {
      try {
        await widget.apiClient.post('/api/games/library/launch', {
          'gameId': game.id,
          'playtimeDeltaSeconds': 0,
        });
        final hb = await widget.apiClient.post('/api/sessions/heartbeat', {
          'gameId': game.id,
          'lat': 41.0082,
          'lng': 28.9784,
        });
        if (hb['active'] == true) {
          sessionNote = ' • Radar durumu güncellendi';
        } else if (hb['reason'] == 'safe_zone') {
          sessionNote = ' • Güvenli Bölge (${hb['zoneLabel']}) içinde konum duraklatıldı';
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _activeGameTitle = game.title);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          (launchedNatively
                  ? '${game.title} başlatıldı!'
                  : '${game.title} başlatma simülasyonu (bu cihazda paket bulunamadı).') +
              sessionNote,
        ),
      ),
    );
  }

  Future<void> _endActiveSession() async {
    if (widget.isAuthenticated) {
      try {
        await widget.apiClient.delete('/api/sessions/current');
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _activeGameTitle = null);
  }

  @override
  Widget build(BuildContext context) {
    final genres = ['Tümü', 'MOBA', 'Action', 'Battle Royale', 'Party', 'Other'];
    final filtered = _installedGames.where((g) {
      final matchesGenre = _selectedGenre == 'Tümü' || g.genre == _selectedGenre;
      final matchesSearch = _searchQuery.isEmpty ||
          g.title.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesGenre && matchesSearch;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('GameHub Başlatıcı'),
        actions: [
          if (!widget.isAuthenticated)
            TextButton.icon(
              onPressed: widget.onOpenAuth,
              icon: const Icon(Icons.login, size: 18),
              label: const Text('Giriş'),
            ),
          IconButton(
            icon: _scanning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            tooltip: 'Kurulu Oyunları Tara',
            onPressed: _scanning ? null : _scanAndSyncGames,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_activeGameTitle != null)
            MaterialBanner(
              content: Text('Şu an oynanıyor: $_activeGameTitle'),
              leading: const Icon(Icons.play_circle_filled),
              actions: [
                TextButton(
                  onPressed: _endActiveSession,
                  child: const Text('Oturumu Bitir'),
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Oyun ara...',
                prefixIcon: Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              scrollDirection: Axis.horizontal,
              itemCount: genres.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final genre = genres[index];
                return ChoiceChip(
                  label: Text(genre),
                  selected: _selectedGenre == genre,
                  onSelected: (_) => setState(() => _selectedGenre = genre),
                );
              },
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('Eşleşen oyun bulunamadı.'))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final game = filtered[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Text(game.title.substring(0, 1)),
                          ),
                          title: Text(game.title),
                          subtitle: Text(
                            '${game.genre} • ${game.totalPlaytimeMinutes} dk • ${game.lastPlayedLabel ?? "Yeni"}',
                          ),
                          trailing: FilledButton.icon(
                            icon: const Icon(Icons.play_arrow, size: 18),
                            label: const Text('Başlat'),
                            onPressed: () => _launchGame(game),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
