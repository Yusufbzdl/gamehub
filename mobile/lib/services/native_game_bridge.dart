import 'package:flutter/services.dart';

class ScannedGame {
  const ScannedGame({required this.packageName, required this.title});

  final String packageName;
  final String title;
}

class NativeGameBridge {
  static const _channel = MethodChannel('com.gamehub/native_games');

  Future<List<ScannedGame>> getInstalledGames() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getInstalledGames');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (m) => ScannedGame(
              packageName: (m['packageName'] as String?) ?? '',
              title: (m['title'] as String?) ?? 'Bilinmeyen Oyun',
            ),
          )
          .where((g) => g.packageName.isNotEmpty)
          .toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<bool> launchGame(String packageName) async {
    try {
      final launched = await _channel.invokeMethod<bool>(
        'launchGame',
        {'packageName': packageName},
      );
      return launched ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
