import 'package:flutter/material.dart';
import '../models/nearby_player.dart';
import '../services/api_client.dart';

class MapRadarScreen extends StatefulWidget {
  const MapRadarScreen({
    super.key,
    required this.privacyMode,
    required this.apiClient,
    required this.isAuthenticated,
  });

  final String privacyMode;
  final ApiClient apiClient;
  final bool isAuthenticated;

  @override
  State<MapRadarScreen> createState() => _MapRadarScreenState();
}

class _MapRadarScreenState extends State<MapRadarScreen> {
  bool _locationConsentGiven = false;
  bool _loading = false;
  double _radiusKm = 3.0;
  String _selectedGenre = 'Tümü';

  List<NearbyPlayer> _nearbyPlayers = const [
    NearbyPlayer(
      userId: 'u1',
      username: 'eren_wr',
      gameId: '1',
      gameTitle: 'League of Legends: Wild Rift',
      gameGenre: 'MOBA',
      distanceKm: 0.6,
      geohash: 'sxk97w',
      isFriend: true,
    ),
    NearbyPlayer(
      userId: 'u2',
      username: 'selin_bs',
      gameId: '2',
      gameTitle: 'Brawl Stars',
      gameGenre: 'Action',
      distanceKm: 1.4,
      geohash: 'sxk97y',
      isFriend: false,
    ),
  ];

  Future<void> _fetchNearby() async {
    if (!widget.isAuthenticated) return;
    setState(() => _loading = true);
    try {
      final genreParam =
          _selectedGenre == 'Tümü' ? '' : '&genre=${Uri.encodeComponent(_selectedGenre)}';
      final res = await widget.apiClient.get(
        '/api/radar/nearby?lat=41.0082&lng=28.9784&radiusKm=$_radiusKm$genreParam',
      );
      final list = (res['players'] as List<dynamic>?) ?? [];
      if (!mounted) return;
      setState(() {
        _nearbyPlayers = list.map((item) {
          final m = item as Map<String, dynamic>;
          return NearbyPlayer(
            userId: m['userId'] as String,
            username: m['username'] as String,
            gameId: (m['gameId'] as String?) ?? '',
            gameTitle: m['gameTitle'] as String,
            gameGenre: (m['gameGenre'] as String?) ?? 'Other',
            distanceKm: (m['distanceKm'] as num).toDouble(),
            geohash: m['geohash'] as String,
            isFriend: (m['isFriend'] as bool?) ?? false,
          );
        }).toList();
      });
    } catch (_) {
      // Keep current list if offline
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_locationConsentGiven) {
      return Scaffold(
        appBar: AppBar(title: const Text('Canlı Oyun Haritası')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.radar, size: 72),
              const SizedBox(height: 16),
              Text(
                'Yakındaki Oyuncuları Keşfet',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'Konumunuz hiçbir zaman tam adres olarak paylaşılmaz; sunucu tarafında mahalle düzeyinde (~600m) bulanıklaştırılır.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () {
                  setState(() => _locationConsentGiven = true);
                  _fetchNearby();
                },
                child: const Text('Konum İzni Ver ve Haritayı Aç'),
              ),
            ],
          ),
        ),
      );
    }

    final genres = ['Tümü', 'MOBA', 'Action', 'Battle Royale', 'Party'];
    final filtered = _nearbyPlayers.where((p) {
      final inRadius = p.distanceKm <= _radiusKm;
      final inGenre = _selectedGenre == 'Tümü' || p.gameGenre == _selectedGenre;
      return inRadius && inGenre;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Canlı Oyun Haritası'),
        actions: [
          IconButton(
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onPressed: _loading ? null : _fetchNearby,
          ),
        ],
      ),
      body: Column(
        children: [
          if (widget.privacyMode == 'ghost')
            const MaterialBanner(
              content: Text('Hayalet Modu aktif: Konumunuz gizli.'),
              leading: Icon(Icons.visibility_off),
              actions: [SizedBox.shrink()],
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Text('Mesafe: ${_radiusKm.toStringAsFixed(1)} km'),
                Expanded(
                  child: Slider(
                    min: 1,
                    max: 10,
                    divisions: 9,
                    value: _radiusKm,
                    onChanged: (v) => setState(() => _radiusKm = v),
                    onChangeEnd: (_) => _fetchNearby(),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: genres.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final genre = genres[index];
                return FilterChip(
                  label: Text(genre),
                  selected: _selectedGenre == genre,
                  onSelected: (_) {
                    setState(() => _selectedGenre = genre);
                    _fetchNearby();
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('Yakında aktif oyuncu bulunamadı.'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final player = filtered[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Icon(player.isFriend ? Icons.star : Icons.person),
                          ),
                          title: Text('${player.username} • ${player.gameTitle}'),
                          subtitle: Text(
                            '~${player.distanceKm} km uzaklıkta • Bölge: ${player.geohash}',
                          ),
                          trailing: OutlinedButton(
                            onPressed: () async {
                              if (widget.isAuthenticated && player.gameId.isNotEmpty) {
                                try {
                                  await widget.apiClient.post('/api/invites', {
                                    'targetUserId': player.userId,
                                    'gameId': player.gameId,
                                  });
                                } catch (_) {}
                              }
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${player.username} kullanıcısına oyun daveti gönderildi.',
                                  ),
                                ),
                              );
                            },
                            child: const Text('Davet Et'),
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
