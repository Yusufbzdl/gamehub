import 'package:flutter/material.dart';
import 'models/game_item.dart';
import 'screens/auth_screen.dart';
import 'screens/friends_screen.dart';
import 'screens/gamehub_screen.dart';
import 'screens/map_radar_screen.dart';
import 'screens/privacy_screen.dart';
import 'screens/stats_screen.dart';
import 'services/api_client.dart';
import 'services/native_game_bridge.dart';

void main() {
  runApp(const GameHubApp());
}

class GameHubApp extends StatefulWidget {
  const GameHubApp({super.key});

  @override
  State<GameHubApp> createState() => _GameHubAppState();
}

class _GameHubAppState extends State<GameHubApp> {
  final _apiClient = ApiClient();
  final _nativeBridge = NativeGameBridge();

  int _currentIndex = 0;
  String _privacyMode = 'friends';
  bool _showAuth = false;

  List<GameItem> _games = const [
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

  bool get _isAuthenticated => _apiClient.token != null;

  @override
  Widget build(BuildContext context) {
    Widget home;
    if (_showAuth) {
      home = AuthScreen(
        apiClient: _apiClient,
        onAuthenticated: (user) {
          setState(() {
            _privacyMode = (user['privacy_mode'] as String?) ?? 'friends';
            _showAuth = false;
          });
        },
        onDemoMode: () => setState(() => _showAuth = false),
      );
    } else {
      final screens = [
        GameHubScreen(
          games: _games,
          onGamesUpdated: (updated) => setState(() => _games = updated),
          apiClient: _apiClient,
          nativeBridge: _nativeBridge,
          isAuthenticated: _isAuthenticated,
          onOpenAuth: () => setState(() => _showAuth = true),
        ),
        StatsScreen(
          games: _games,
          apiClient: _apiClient,
          isAuthenticated: _isAuthenticated,
        ),
        MapRadarScreen(
          privacyMode: _privacyMode,
          apiClient: _apiClient,
          isAuthenticated: _isAuthenticated,
        ),
        FriendsScreen(
          apiClient: _apiClient,
          isAuthenticated: _isAuthenticated,
        ),
        PrivacyScreen(
          privacyMode: _privacyMode,
          onPrivacyModeChanged: (mode) => setState(() => _privacyMode = mode),
          apiClient: _apiClient,
          isAuthenticated: _isAuthenticated,
          onLoggedOut: () {
            _apiClient.token = null;
            setState(() => _currentIndex = 0);
          },
        ),
      ];

      home = Scaffold(
        body: screens[_currentIndex],
        bottomNavigationBar: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (index) => setState(() => _currentIndex = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.sports_esports_outlined),
              selectedIcon: Icon(Icons.sports_esports),
              label: 'GameHub',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'İstatistik',
            ),
            NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map),
              label: 'Harita',
            ),
            NavigationDestination(
              icon: Icon(Icons.group_outlined),
              selectedIcon: Icon(Icons.group),
              label: 'Sosyal',
            ),
            NavigationDestination(
              icon: Icon(Icons.security_outlined),
              selectedIcon: Icon(Icons.security),
              label: 'Gizlilik',
            ),
          ],
        ),
      );
    }

    return MaterialApp(
      title: 'GameHub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6366F1),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: home,
    );
  }
}
