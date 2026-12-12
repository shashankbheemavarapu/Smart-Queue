import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String defaultOverpassUrl =
      'https://overpass.openstreetmap.fr/api/interpreter';

  /// Primary Overpass endpoint, overrideable via:
  /// `--dart-define=OVERPASS_URL=https://overpass.private.coffee/api/interpreter`
  static const String overpassUrl = String.fromEnvironment(
    'OVERPASS_URL',
    defaultValue: defaultOverpassUrl,
  );

  // Verified CORS-enabled Overpass mirrors ordered by live reliability.
  static const List<String> _webOverpassMirrors = [
    'https://overpass.openstreetmap.fr/api/interpreter',
    'https://overpass-api.de/api/interpreter',
    'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
  ];

  static const List<String> _nativeOverpassMirrors = [
    'https://overpass.openstreetmap.fr/api/interpreter',
    'https://overpass-api.de/api/interpreter',
    'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
  ];

  /// Ordered Overpass endpoints with configurable primary server first,
  /// followed by deduplicated platform-compatible public fallback mirrors.
  static List<String> get overpassEndpoints {
    final endpoints = <String>[];
    final primary = overpassUrl.trim();
    final hasCustomPrimary =
        primary.isNotEmpty && primary != defaultOverpassUrl;
    if (hasCustomPrimary) {
      endpoints.add(primary);
    }
    final mirrors = kIsWeb ? _webOverpassMirrors : _nativeOverpassMirrors;
    for (final mirror in mirrors) {
      if (!endpoints.contains(mirror)) {
        endpoints.add(mirror);
      }
    }
    return List.unmodifiable(endpoints);
  }

  static const String photonSearchUrl = 'https://photon.komoot.io/api/';
  static const String nominatimSearchUrl =
      'https://nominatim.openstreetmap.org/search';
  static const String nominatimReverseUrl =
      'https://nominatim.openstreetmap.org/reverse';

  /// Optional deployed Cloud Function HTTPS endpoint for QueueBot AI.
  /// Provide at build/run time via:
  /// `--dart-define=QUEUEBOT_FUNCTION_URL=https://<region>-smart-queue-64d5f.cloudfunctions.net/queueBot`
  static const String queueBotFunctionUrl = String.fromEnvironment(
    'QUEUEBOT_FUNCTION_URL',
  );
}
