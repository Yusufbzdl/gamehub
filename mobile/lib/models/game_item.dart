class GameItem {
  const GameItem({
    required this.id,
    required this.packageName,
    required this.title,
    required this.genre,
    required this.totalPlaytimeMinutes,
    this.lastPlayedLabel,
  });

  final String id;
  final String packageName;
  final String title;
  final String genre;
  final int totalPlaytimeMinutes;
  final String? lastPlayedLabel;
}
