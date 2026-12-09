/// Holds distance and estimated travel time between two points.
/// Computed via Haversine formula — no external API required.
class DistanceInfo {
  /// Human-readable distance, e.g. "2.3 km" or "450 m"
  final String distanceText;

  /// Distance in metres (integer)
  final int distanceValue;

  /// Estimated driving duration, e.g. "8 min"
  final String durationText;

  /// Estimated driving duration in seconds
  final int durationValue;

  /// Estimated walking duration, e.g. "28 min walk"
  final String? walkingDurationText;

  const DistanceInfo({
    required this.distanceText,
    required this.distanceValue,
    required this.durationText,
    required this.durationValue,
    this.walkingDurationText,
  });
}
