class NearbyPlayer {
  const NearbyPlayer({
    required this.userId,
    required this.username,
    required this.gameId,
    required this.gameTitle,
    required this.gameGenre,
    required this.distanceKm,
    required this.geohash,
    required this.isFriend,
  });

  final String userId;
  final String username;
  final String gameId;
  final String gameTitle;
  final String gameGenre;
  final double distanceKm;
  final String geohash;
  final bool isFriend;
}
