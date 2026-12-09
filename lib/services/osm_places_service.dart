import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/distance_info.dart';
import '../models/nearby_place.dart';
import '../models/place_details.dart';

class OsmPlacesException implements Exception {
  final String message;
  final int? statusCode;

  const OsmPlacesException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class _CachedPlaces {
  final List<NearbyPlace> places;
  final DateTime cachedAt;
  const _CachedPlaces(this.places, this.cachedAt);

  bool get isFresh =>
      DateTime.now().difference(cachedAt) < const Duration(minutes: 5);
}

class OsmPlacesService {
  static const Duration _defaultTimeout = Duration(seconds: 10);
  static const Duration _searchDebounceDuration = Duration(milliseconds: 500);
  static const Set<int> _retryableStatusCodes = {429, 502, 503, 504};

  final http.Client? _injectedClient;
  late final http.Client _client;
  final List<String> _overpassEndpoints;
  final Duration _timeout;
  final Duration _retryDelay;

  OsmPlacesService({
    http.Client? httpClient,
    List<String>? overpassEndpoints,
    Duration? timeout,
    Duration? retryDelay,
  })  : _injectedClient = httpClient,
        _client = httpClient ?? http.Client(),
        _overpassEndpoints = overpassEndpoints ?? ApiConfig.overpassEndpoints,
        _timeout = timeout ?? _defaultTimeout,
        _retryDelay = retryDelay ?? const Duration(milliseconds: 800);

  // Chennai fallback when location services/permissions are unavailable.
  static Position defaultFallbackPosition() => Position(
        latitude: 13.0827,
        longitude: 80.2707,
        timestamp: DateTime.now(),
        accuracy: 10,
        altitude: 0,
        heading: 0,
        speed: 0,
        speedAccuracy: 0,
        altitudeAccuracy: 0,
        headingAccuracy: 0,
      );

  static final Map<String, _CachedPlaces> _nearbyCache = {};
  static final Map<String, _CachedPlaces> _categoryFallbackCache = {};
  static final Map<String, _CachedPlaces> _searchCache = {};

  static final Map<String, Future<List<NearbyPlace>>> _inFlightNearby = {};
  static final Map<String, Future<List<NearbyPlace>>> _inFlightSearch = {};

  @visibleForTesting
  static void clearCacheForTest() {
    _nearbyCache.clear();
    _categoryFallbackCache.clear();
    _searchCache.clear();
    _inFlightNearby.clear();
    _inFlightSearch.clear();
  }

  Timer? _debounceTimer;
  Completer<List<NearbyPlace>>? _pendingSearchCompleter;
  bool _isDisposed = false;

  bool lastResultFromCache = false;
  DateTime? lastCachedAt;

  void dispose() {
    _isDisposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (_pendingSearchCompleter != null &&
        !_pendingSearchCompleter!.isCompleted) {
      _pendingSearchCompleter!.complete(const []);
    }
    _pendingSearchCompleter = null;
    if (_injectedClient == null) {
      _client.close();
    }
  }

  static Map<String, String> get _osmHeaders {
    // Browsers disallow programmatic User-Agent/Referer overrides on CORS fetches.
    if (kIsWeb) {
      return const {'Accept': 'application/json'};
    }
    return const {
      'Accept': 'application/json',
      'User-Agent': 'SmartQueue/1.0 (https://smart-queue-64d5f.web.app)',
      'Referer': 'https://smart-queue-64d5f.web.app',
    };
  }

  /// Resolves the device/browser position, falling back cleanly to Chennai.
  Future<Position> getCurrentOrFallbackPosition() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return defaultFallbackPosition();

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
          ),
        ).timeout(const Duration(seconds: 5));
      }
    } catch (_) {}
    return defaultFallbackPosition();
  }

  Future<List<NearbyPlace>> getNearbyPlaces({
    required Position position,
    required String categoryType,
    double radiusInMeters = 8000,
  }) async {
    if (_isDisposed) return const [];

    final normalizedCat = categoryType.trim();
    final catKey = normalizedCat.toLowerCase();
    final cacheKey =
        '${position.latitude.toStringAsFixed(2)}_${position.longitude.toStringAsFixed(2)}_${catKey}_${radiusInMeters.toInt()}';

    final cached = _nearbyCache[cacheKey];
    if (cached != null && cached.isFresh) {
      lastResultFromCache = true;
      lastCachedAt = cached.cachedAt;
      return cached.places;
    }

    final existingInFlight = _inFlightNearby[cacheKey];
    if (existingInFlight != null) {
      debugPrint(
        '[OsmPlacesService] Joining in-flight Overpass request for $cacheKey',
      );
      return existingInFlight;
    }

    final future = _executeNearbyOverpass(
      position: position,
      normalizedCat: normalizedCat,
      catKey: catKey,
      cacheKey: cacheKey,
      radiusInMeters: radiusInMeters,
    );

    _inFlightNearby[cacheKey] = future;
    try {
      return await future;
    } finally {
      _inFlightNearby.remove(cacheKey);
    }
  }

  Future<List<NearbyPlace>> _executeNearbyOverpass({
    required Position position,
    required String normalizedCat,
    required String catKey,
    required String cacheKey,
    required double radiusInMeters,
  }) async {
    final query = _buildOverpassQuery(
      lat: position.latitude,
      lon: position.longitude,
      radiusMeters: radiusInMeters.toInt().clamp(1000, 50000),
      category: normalizedCat,
    );

    try {
      final response = await _fetchOverpassWithFailover(query);
      final decoded = json.decode(response.body) as Map<String, dynamic>;
      final elements = decoded['elements'] as List<dynamic>? ?? const [];

      final places = <NearbyPlace>[];
      final seenNames = <String>{};

      for (final raw in elements) {
        try {
          final place = NearbyPlace.fromOverpassJson(
            raw as Map<String, dynamic>,
            normalizedCat,
          );
          final dedupKey = place.name.toLowerCase();
          if (!seenNames.add(dedupKey)) continue;
          place.distanceInKm = haversineDistanceKm(
            position.latitude,
            position.longitude,
            place.latitude,
            place.longitude,
          );
          places.add(place);
        } catch (_) {
          // Skip unnamed or coordinate-less OSM nodes cleanly.
        }
      }

      places.sort((a, b) => a.distanceInKm.compareTo(b.distanceInKm));
      final capped = places.take(30).toList();
      final now = DateTime.now();
      _nearbyCache[cacheKey] = _CachedPlaces(capped, now);
      if (capped.isNotEmpty) {
        _categoryFallbackCache[catKey] = _CachedPlaces(capped, now);
      }
      lastResultFromCache = false;
      lastCachedAt = now;
      return capped;
    } catch (e) {
      if (_isDisposed) return const [];

      final fallback = _nearbyCache[cacheKey] ?? _categoryFallbackCache[catKey];
      if (fallback != null && fallback.places.isNotEmpty) {
        for (final p in fallback.places) {
          p.distanceInKm = haversineDistanceKm(
            position.latitude,
            position.longitude,
            p.latitude,
            p.longitude,
          );
        }
        lastResultFromCache = true;
        lastCachedAt = fallback.cachedAt;
        debugPrint(
          '[OsmPlacesService] All Overpass servers failed ($e). Serving ${fallback.places.length} cached places from ${fallback.cachedAt.toIso8601String()}.',
        );
        return fallback.places;
      }

      if (e is OsmPlacesException) rethrow;
      throw OsmPlacesException(
        'Live map servers are temporarily busy. Please check your connection and tap Retry.',
      );
    }
  }

  Future<http.Response> _fetchOverpassWithFailover(String query) async {
    int? lastStatusCode;
    Object? lastError;

    for (final endpoint in _overpassEndpoints) {
      if (_isDisposed) {
        throw const OsmPlacesException('Request cancelled.');
      }
      final uri = Uri.parse(endpoint).replace(queryParameters: {'data': query});

      // Bounded retries (max 2 attempts per mirror: initial + 1 retry)
      for (int attempt = 0; attempt < 2; attempt++) {
        if (_isDisposed) {
          throw const OsmPlacesException('Request cancelled.');
        }
        try {
          final response =
              await _client.get(uri, headers: _osmHeaders).timeout(_timeout);

          if (response.statusCode == 200) {
            if (attempt > 0 || endpoint != _overpassEndpoints.first) {
              debugPrint(
                '[OsmPlacesService] Overpass succeeded via $endpoint (attempt ${attempt + 1})',
              );
            }
            return response;
          }

          lastStatusCode = response.statusCode;
          lastError = 'HTTP ${response.statusCode}';
          debugPrint(
            '[OsmPlacesService] Overpass $endpoint failed with HTTP ${response.statusCode} (attempt ${attempt + 1}/2)',
          );

          if (_retryableStatusCodes.contains(response.statusCode) &&
              attempt == 0) {
            final delay = response.statusCode == 429
                ? _retryDelay * 2
                : _retryDelay;
            if (delay > Duration.zero) await Future.delayed(delay);
            continue;
          }
          break; // Move to next mirror on non-retryable or exhausted retries
        } on TimeoutException catch (e) {
          lastError = e;
          debugPrint(
            '[OsmPlacesService] Overpass $endpoint timed out after ${_timeout.inSeconds}s (attempt ${attempt + 1}/2)',
          );
          if (attempt == 0 && _retryDelay > Duration.zero) {
            await Future.delayed(_retryDelay);
            continue;
          }
          break;
        } catch (e) {
          lastError = e;
          debugPrint(
            '[OsmPlacesService] Overpass $endpoint error (attempt ${attempt + 1}/2): $e',
          );
          if (_isDisposed) {
            throw const OsmPlacesException('Request cancelled.');
          }
          if (attempt == 0 && _retryDelay > Duration.zero) {
            await Future.delayed(_retryDelay);
            continue;
          }
          break;
        }
      }
    }

    if (lastStatusCode != null && _retryableStatusCodes.contains(lastStatusCode)) {
      throw OsmPlacesException(
        'OpenStreetMap servers are temporarily overloaded (HTTP $lastStatusCode). Please try again shortly.',
        statusCode: lastStatusCode,
      );
    }
    throw OsmPlacesException(
      'Unable to reach OpenStreetMap servers (${lastError ?? 'network error'}). Please try again.',
      statusCode: lastStatusCode,
    );
  }

  /// Debounced 500ms wrapper around [searchPlacesByText] for live search boxes.
  Future<List<NearbyPlace>> searchPlacesByTextDebounced({
    required String query,
    required Position currentPosition,
    String categoryType = 'All',
  }) {
    _debounceTimer?.cancel();
    if (_pendingSearchCompleter != null &&
        !_pendingSearchCompleter!.isCompleted) {
      _pendingSearchCompleter!.complete(const []);
    }
    if (_isDisposed) return Future.value(const []);

    final completer = Completer<List<NearbyPlace>>();
    _pendingSearchCompleter = completer;

    _debounceTimer = Timer(_searchDebounceDuration, () async {
      if (_isDisposed) {
        if (!completer.isCompleted) completer.complete(const []);
        return;
      }
      try {
        final results = await searchPlacesByText(
          query: query,
          currentPosition: currentPosition,
          categoryType: categoryType,
        );
        if (!completer.isCompleted) completer.complete(results);
      } catch (e) {
        if (!completer.isCompleted) completer.completeError(e);
      }
    });
    return completer.future;
  }

  Future<List<NearbyPlace>> searchPlacesByText({
    required String query,
    required Position currentPosition,
    String categoryType = 'All',
  }) async {
    if (_isDisposed) return const [];
    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) return [];

    // If user is simply browsing by category name, Overpass gives much richer nearby venues.
    final catLower = categoryType.toLowerCase();
    final qLower = trimmedQuery.toLowerCase();
    if (qLower == catLower ||
        qLower == 'hospital' ||
        qLower == 'temple' ||
        qLower == 'restaurant' ||
        qLower == 'govt office') {
      return getNearbyPlaces(
        position: currentPosition,
        categoryType: categoryType == 'All' ? trimmedQuery : categoryType,
      );
    }

    final searchTerm = categoryType != 'All' &&
            !qLower.contains(catLower.replaceAll('s', ''))
        ? '$trimmedQuery $categoryType'
        : trimmedQuery;

    final cacheKey =
        '${searchTerm.toLowerCase()}_${currentPosition.latitude.toStringAsFixed(2)}_${currentPosition.longitude.toStringAsFixed(2)}';
    final cached = _searchCache[cacheKey];
    if (cached != null && cached.isFresh) {
      lastResultFromCache = true;
      lastCachedAt = cached.cachedAt;
      return cached.places;
    }

    final existingInFlight = _inFlightSearch[cacheKey];
    if (existingInFlight != null) {
      debugPrint(
        '[OsmPlacesService] Joining in-flight Nominatim search for "$searchTerm"',
      );
      return existingInFlight;
    }

    final future = _executeNominatimSearch(
      trimmedQuery: trimmedQuery,
      searchTerm: searchTerm,
      categoryType: categoryType,
      cacheKey: cacheKey,
      currentPosition: currentPosition,
    );

    _inFlightSearch[cacheKey] = future;
    try {
      return await future;
    } finally {
      _inFlightSearch.remove(cacheKey);
    }
  }

  Future<List<NearbyPlace>> _executeNominatimSearch({
    required String trimmedQuery,
    required String searchTerm,
    required String categoryType,
    required String cacheKey,
    required Position currentPosition,
  }) async {
    final lat = currentPosition.latitude;
    final lon = currentPosition.longitude;
    const delta = 0.45;
    final viewbox =
        '${lon - delta},${lat + delta},${lon + delta},${lat - delta}';

    Future<List<NearbyPlace>> runNominatim({required bool bounded}) async {
      final uri = Uri.parse(ApiConfig.nominatimSearchUrl).replace(
        queryParameters: {
          'q': searchTerm,
          'format': 'jsonv2',
          'addressdetails': '1',
          'limit': '20',
          if (bounded) 'viewbox': viewbox,
          if (bounded) 'bounded': '1',
        },
      );

      http.Response? response;
      int? lastStatus;
      for (int attempt = 0; attempt < 2; attempt++) {
        if (_isDisposed) {
          throw const OsmPlacesException('Search cancelled.');
        }
        response =
            await _client.get(uri, headers: _osmHeaders).timeout(_timeout);
        if (response.statusCode == 200) break;
        lastStatus = response.statusCode;
        debugPrint(
          '[OsmPlacesService] Nominatim failed with HTTP ${response.statusCode} (attempt ${attempt + 1}/2)',
        );
        if (_retryableStatusCodes.contains(response.statusCode) &&
            attempt == 0 &&
            _retryDelay > Duration.zero) {
          await Future.delayed(_retryDelay);
          continue;
        }
        throw OsmPlacesException(
          'Search service unavailable (HTTP $lastStatus). Please retry.',
          statusCode: lastStatus,
        );
      }

      final list = json.decode(response!.body) as List<dynamic>;
      final parsed = <NearbyPlace>[];
      for (final raw in list) {
        try {
          final map = raw as Map<String, dynamic>;
          final inferredCat = categoryType == 'All'
              ? _inferCategoryFromNominatim(map, trimmedQuery)
              : categoryType;
          final place = NearbyPlace.fromNominatimJson(map, inferredCat);
          place.distanceInKm = haversineDistanceKm(
            lat,
            lon,
            place.latitude,
            place.longitude,
          );
          parsed.add(place);
        } catch (_) {}
      }
      parsed.sort((a, b) => a.distanceInKm.compareTo(b.distanceInKm));
      return parsed;
    }

    try {
      var results = await runNominatim(bounded: true);
      if (results.isEmpty) {
        results = await runNominatim(bounded: false);
      }
      final now = DateTime.now();
      _searchCache[cacheKey] = _CachedPlaces(results, now);
      lastResultFromCache = false;
      lastCachedAt = now;
      return results;
    } on OsmPlacesException catch (e) {
      final stale = _searchCache[cacheKey];
      if (stale != null && stale.places.isNotEmpty) {
        lastResultFromCache = true;
        lastCachedAt = stale.cachedAt;
        debugPrint(
          '[OsmPlacesService] Nominatim error ($e). Returning cached search results.',
        );
        return stale.places;
      }
      rethrow;
    } on TimeoutException {
      final stale = _searchCache[cacheKey];
      if (stale != null && stale.places.isNotEmpty) {
        lastResultFromCache = true;
        lastCachedAt = stale.cachedAt;
        return stale.places;
      }
      throw const OsmPlacesException(
        'Location search timed out. Please tap Retry.',
      );
    } catch (e) {
      if (_isDisposed) return const [];
      final stale = _searchCache[cacheKey];
      if (stale != null && stale.places.isNotEmpty) {
        lastResultFromCache = true;
        lastCachedAt = stale.cachedAt;
        return stale.places;
      }
      debugPrint('[OsmPlacesService] Search error: $e');
      throw const OsmPlacesException(
        'Could not complete search right now. Check your connection and tap Retry.',
      );
    }
  }

  /// Reverse geocodes coordinates using Nominatim for city/locality display.
  Future<String> reverseGeocodeArea(double lat, double lon) async {
    if (_isDisposed) return 'Nearby';
    try {
      final uri = Uri.parse(ApiConfig.nominatimReverseUrl).replace(
        queryParameters: {
          'lat': lat.toString(),
          'lon': lon.toString(),
          'format': 'jsonv2',
        },
      );
      final response =
          await _client.get(uri, headers: _osmHeaders).timeout(_timeout);
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final address = data['address'] as Map<String, dynamic>? ?? {};
        final area = address['suburb'] ??
            address['city'] ??
            address['town'] ??
            address['state_district'];
        if (area != null && area.toString().isNotEmpty) {
          return area.toString();
        }
      }
    } catch (_) {}
    return 'Nearby';
  }

  Future<PlaceDetails> getPlaceDetails(NearbyPlace place) async {
    return PlaceDetails.fromNearbyPlace(place);
  }

  String _buildOverpassQuery({
    required double lat,
    required double lon,
    required int radiusMeters,
    required String category,
  }) {
    final c = category.toLowerCase();
    final filterBuffer = StringBuffer();

    if (c == 'all') {
      filterBuffer.write(
        'nwr["amenity"~"hospital|clinic|place_of_worship|restaurant|cafe|townhall|courthouse|post_office"](around:$radiusMeters,$lat,$lon);',
      );
      filterBuffer.write(
        'nwr["office"="government"](around:$radiusMeters,$lat,$lon);',
      );
    } else if (c.contains('hospital') || c.contains('clinic')) {
      filterBuffer.write(
        'nwr["amenity"~"hospital|clinic"](around:$radiusMeters,$lat,$lon);',
      );
    } else if (c.contains('temple') || c.contains('worship')) {
      filterBuffer.write(
        'nwr["amenity"="place_of_worship"](around:$radiusMeters,$lat,$lon);',
      );
    } else if (c.contains('restaurant') || c.contains('dining')) {
      filterBuffer.write(
        'nwr["amenity"~"restaurant|cafe|fast_food"](around:$radiusMeters,$lat,$lon);',
      );
    } else if (c.contains('bank')) {
      filterBuffer.write(
        'nwr["amenity"="bank"](around:$radiusMeters,$lat,$lon);',
      );
    } else if (c.contains('bus')) {
      filterBuffer.write(
        'nwr["amenity"="bus_station"](around:$radiusMeters,$lat,$lon);',
      );
    } else if (c.contains('college') || c.contains('university')) {
      filterBuffer.write(
        'nwr["amenity"~"college|university"](around:$radiusMeters,$lat,$lon);',
      );
    } else {
      // Government & public offices
      filterBuffer.write(
        'nwr["amenity"~"townhall|courthouse|post_office|police|public_building"](around:$radiusMeters,$lat,$lon);',
      );
      filterBuffer.write(
        'nwr["office"="government"](around:$radiusMeters,$lat,$lon);',
      );
    }

    return '[out:json][timeout:10];(${filterBuffer.toString()});out center 35;';
  }

  String _inferCategoryFromNominatim(
    Map<String, dynamic> raw,
    String query,
  ) {
    final category = (raw['category'] ?? '').toString().toLowerCase();
    final type = (raw['type'] ?? '').toString().toLowerCase();
    final q = query.toLowerCase();
    if (category == 'healthcare' ||
        type == 'hospital' ||
        type == 'clinic' ||
        q.contains('hospital')) {
      return 'Hospital';
    }
    if (type == 'place_of_worship' || q.contains('temple')) {
      return 'Temple';
    }
    if (type == 'restaurant' ||
        type == 'cafe' ||
        type == 'fast_food' ||
        q.contains('restaurant')) {
      return 'Restaurant';
    }
    if (type == 'bank' || q.contains('bank')) {
      return 'Bank';
    }
    return 'Govt Office';
  }

  static double haversineDistanceKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * (math.pi / 180);
    final dLon = (lon2 - lon1) * (math.pi / 180);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * (math.pi / 180)) *
            math.cos(lat2 * (math.pi / 180)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }

  static DistanceInfo haversineDistanceInfo(
    double fromLat,
    double fromLon,
    double toLat,
    double toLon,
  ) {
    final distKm = haversineDistanceKm(fromLat, fromLon, toLat, toLon);
    final distM = (distKm * 1000).round();
    final drivingMinutes = (distKm / 30 * 60).round();
    final walkingMinutes = (distKm / 5 * 60).round();
    return DistanceInfo(
      distanceText: distKm < 1 ? '$distM m' : '${distKm.toStringAsFixed(1)} km',
      distanceValue: distM,
      durationText: drivingMinutes < 1 ? '< 1 min' : '$drivingMinutes min',
      durationValue: drivingMinutes * 60,
      walkingDurationText: walkingMinutes < 60
          ? '$walkingMinutes min walk'
          : '${(walkingMinutes / 60).toStringAsFixed(1)} hr walk',
    );
  }
}
