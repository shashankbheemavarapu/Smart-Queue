class ApiConfig {
  static const String defaultOverpassUrl =
      'https://overpass-api.de/api/interpreter';

  /// Primary Overpass endpoint, overrideable via:
  /// `--dart-define=OVERPASS_URL=https://overpass.kumi.systems/api/interpreter`
  static const String overpassUrl = String.fromEnvironment(
    'OVERPASS_URL',
    defaultValue: defaultOverpassUrl,
  );

  static const List<String> _secondaryOverpassUrls = [
    'https://overpass.kumi.systems/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
  ];

  /// Ordered Overpass endpoints with configurable primary server first,
  /// followed by deduplicated public fallback mirrors.
  static List<String> get overpassEndpoints {
    final endpoints = <String>[overpassUrl.trim()];
    for (final mirror in _secondaryOverpassUrls) {
      if (!endpoints.contains(mirror)) {
        endpoints.add(mirror);
      }
    }
    return List.unmodifiable(endpoints);
  }

  static const String nominatimSearchUrl =
      'https://nominatim.openstreetmap.org/search';
  static const String nominatimReverseUrl =
      'https://nominatim.openstreetmap.org/reverse';

  /// Optional deployed Cloud Function HTTPS endpoint for QueueBot AI.
  /// Provide at build/run time via:
  /// `--dart-define=QUEUEBOT_FUNCTION_URL=https://<region>-smart-queue-64d5f.cloudfunctions.net/queueBot`
  static const String queueBotFunctionUrl =
      String.fromEnvironment('QUEUEBOT_FUNCTION_URL');
}
