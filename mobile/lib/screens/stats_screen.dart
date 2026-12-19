import 'package:flutter/material.dart';
import '../models/game_item.dart';
import '../services/api_client.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({
    super.key,
    required this.games,
    required this.apiClient,
    required this.isAuthenticated,
  });

  final List<GameItem> games;
  final ApiClient apiClient;
  final bool isAuthenticated;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  List<GameItem>? _remoteGames;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.isAuthenticated) {
      _loadStats();
    }
  }

  Future<void> _loadStats() async {
    setState(() => _loading = true);
    try {
      final res = await widget.apiClient.get('/api/games/stats');
      final list = (res['games'] as List<dynamic>?) ?? [];
      if (!mounted) return;
      setState(() {
        _remoteGames = list.map((item) {
          final m = item as Map<String, dynamic>;
          return GameItem(
            id: m['game_id'] as String,
            packageName: (m['package_name'] as String?) ?? '',
            title: m['title'] as String,
            genre: (m['genre'] as String?) ?? 'Other',
            totalPlaytimeMinutes: ((m['total_playtime'] as int?) ?? 0) ~/ 60,
            lastPlayedLabel: m['last_played_at'] != null ? 'Son oynanan' : null,
          );
        }).toList();
      });
    } catch (_) {
      // Fallback to local games list
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatDuration(int minutes) {
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    if (hours == 0) return '$mins dk';
    if (mins == 0) return '$hours sa';
    return '$hours sa $mins dk';
  }

  @override
  Widget build(BuildContext context) {
    final games = List<GameItem>.from(_remoteGames ?? widget.games)
      ..sort((a, b) => b.totalPlaytimeMinutes.compareTo(a.totalPlaytimeMinutes));

    final totalMinutes = games.fold<int>(0, (sum, g) => sum + g.totalPlaytimeMinutes);
    final mostPlayed = games.isNotEmpty ? games.first : null;

    final genreTotals = <String, int>{};
    for (final g in games) {
      genreTotals[g.genre] = (genreTotals[g.genre] ?? 0) + g.totalPlaytimeMinutes;
    }
    final sortedGenres = genreTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Oyun İstatistikleri'),
        actions: [
          if (widget.isAuthenticated)
            IconButton(
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              onPressed: _loading ? null : _loadStats,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Toplam Süre', style: TextStyle(fontSize: 12)),
                        const SizedBox(height: 6),
                        Text(
                          _formatDuration(totalMinutes),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Kütüphane', style: TextStyle(fontSize: 12)),
                        const SizedBox(height: 6),
                        Text(
                          '${games.length} Oyun',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (mostPlayed != null) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.emoji_events, color: Colors.amber),
                title: Text('En Çok Oynanan: ${mostPlayed.title}'),
                subtitle: Text(
                  '${_formatDuration(mostPlayed.totalPlaytimeMinutes)} • ${mostPlayed.genre}',
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            'Türlere Göre Dağılım',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ...sortedGenres.map((entry) {
            final ratio = totalMinutes > 0 ? entry.value / totalMinutes : 0.0;
            final pct = (ratio * 100).round();
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(entry.key),
                      Text('${_formatDuration(entry.value)} (%$pct)'),
                    ],
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(value: ratio),
                ],
              ),
            );
          }),
          const SizedBox(height: 16),
          const Text(
            'Oyun Bazlı Süre Sıralaması',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ...games.map((g) {
            final ratio = totalMinutes > 0 ? g.totalPlaytimeMinutes / totalMinutes : 0.0;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(child: Text(g.title.substring(0, 1))),
                title: Text(g.title),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_formatDuration(g.totalPlaytimeMinutes)} • ${g.lastPlayedLabel ?? "Yeni"}',
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: ratio),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
