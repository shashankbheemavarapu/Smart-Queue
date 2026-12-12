import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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

class OsmPlacesCancelledException extends OsmPlacesException {
  const OsmPlacesCancelledException() : super('Request cancelled.');
}

/// Cancellation handle allowing callers to abort outdated category/search calls.
class OsmRequestToken {
  final Completer<void> _cancelCompleter = Completer<void>();
  bool _cancelled = false;

  bool get isCancelled => _cancelled;
  Future<void> get onCancel => _cancelCompleter.future;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    if (!_cancelCompleter.isCompleted) {
      _cancelCompleter.complete();
    }
  }
}

class CachedPlacesSnapshot {
  final List<NearbyPlace> places;
  final DateTime cachedAt;
  final String providerName;
  final bool isFresh;
  final int cacheLookupMs;

  const CachedPlacesSnapshot({
    required this.places,
    required this.cachedAt,
    required this.providerName,
    required this.isFresh,
    required this.cacheLookupMs,
  });
}

class _OverpassResponseError implements Exception {
  final String message;
  final bool permanent;
  const _OverpassResponseError(this.message, {this.permanent = false});

  @override
  String toString() => message;
}

class _CachedPlaces {
  final List<NearbyPlace> places;
  final DateTime cachedAt;
  final String providerName;

  const _CachedPlaces(
    this.places,
    this.cachedAt, {
    this.providerName = 'OpenStreetMap',
  });

  bool get isFresh =>
      DateTime.now().difference(cachedAt) < const Duration(minutes: 5);
}

class OsmPlacesService {
  static const Duration _defaultTimeout = Duration(seconds: 16);
  static const Duration _overpassFailFastTimeout = Duration(seconds: 12);
  static const Duration _searchDebounceDuration = Duration(milliseconds: 450);
  static const Duration _nominatimMinInterval = Duration(milliseconds: 1100);
  static const Duration _overpassMinInterval = Duration(milliseconds: 1400);
  static const Duration _transientCooldownDuration = Duration(seconds: 20);
  static const Duration _forbiddenCooldownDuration = Duration(minutes: 5);
  static const Duration _mirrorCooldownDuration = Duration(minutes: 3);
  static const Duration _positionCacheDuration = Duration(minutes: 2);
  static const Set<int> _retryableStatusCodes = {429, 502, 503, 504};
  static const Set<int> _forbiddenStatusCodes = {401, 403};
  static const String _persistedNearbyPrefix = 'osm_cached_places_v2_';
  static final math.Random _jitterRandom = math.Random();

  final http.Client? _injectedClient;
  late final http.Client _client;
  final List<String> _overpassEndpoints;
  final String _photonSearchUrl;
  final Duration _timeout;
  final Duration _retryDelay;
  final bool _enablePhotonFallback;
  final bool _enablePersistentCache;

  OsmPlacesService({
    http.Client? httpClient,
    List<String>? overpassEndpoints,
    String? photonSearchUrl,
    Duration? timeout,
    Duration? retryDelay,
    bool enablePhotonFallback = true,
    bool enablePersistentCache = true,
  }) : _injectedClient = httpClient,
       _client = httpClient ?? http.Client(),
       _overpassEndpoints = overpassEndpoints ?? ApiConfig.overpassEndpoints,
       _photonSearchUrl = photonSearchUrl ?? ApiConfig.photonSearchUrl,
       _timeout = timeout ?? _defaultTimeout,
       _retryDelay = retryDelay ?? const Duration(milliseconds: 600),
       _enablePhotonFallback = enablePhotonFallback,
       _enablePersistentCache = enablePersistentCache;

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
  static final Map<String, DateTime> _mirrorCooldownUntil = {};
  static final Set<String> _permanentCooldownMirrors = {};
  static String? _lastHealthyOverpassEndpoint;
  static DateTime? _lastNominatimRequestAt;
  static DateTime? _nominatimCooldownUntil;
  static final Map<String, DateTime> _lastOverpassRequestByHost = {};
  static Position? _lastResolvedPosition;
  static DateTime? _lastPositionAt;

  static final Map<String, Future<List<NearbyPlace>>> _inFlightNearby = {};
  static final Map<String, Future<List<NearbyPlace>>> _inFlightSearch = {};

  @visibleForTesting
  static void clearCacheForTest() {
    _nearbyCache.clear();
    _categoryFallbackCache.clear();
    _searchCache.clear();
    _mirrorCooldownUntil.clear();
    _permanentCooldownMirrors.clear();
    _lastHealthyOverpassEndpoint = null;
    _lastNominatimRequestAt = null;
    _nominatimCooldownUntil = null;
    _lastOverpassRequestByHost.clear();
    _lastResolvedPosition = null;
    _lastPositionAt = null;
    _inFlightNearby.clear();
    _inFlightSearch.clear();
  }

  Timer? _debounceTimer;
  Completer<List<NearbyPlace>>? _pendingSearchCompleter;
  bool _isDisposed = false;

  bool lastResultFromCache = false;
  DateTime? lastCachedAt;
  String lastProviderName = 'OpenStreetMap';
  int lastLoadDurationMs = 0;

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
    // Browsers disallow programmatic User-Agent overrides on CORS fetches.
    if (kIsWeb) {
      return const {'Accept': 'application/json'};
    }
    return const {
      'Accept': 'application/json',
      'User-Agent': 'SmartQueue/1.0 (+https://smart-queue-64d5f.web.app)',
    };
  }

  /// Resolves cached/last-known device position first (~5ms) before requesting GPS.
  Future<Position> getCurrentOrFallbackPosition({
    bool forceRefresh = false,
  }) async {
    final cachedAt = _lastPositionAt;
    if (!forceRefresh &&
        _lastResolvedPosition != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _positionCacheDuration) {
      return _lastResolvedPosition!;
    }

    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        final fb = defaultFallbackPosition();
        _lastResolvedPosition = fb;
        _lastPositionAt = DateTime.now();
        return fb;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        if (!forceRefresh) {
          try {
            final lastKnown = await Geolocator.getLastKnownPosition();
            if (lastKnown != null) {
              _lastResolvedPosition = lastKnown;
              _lastPositionAt = DateTime.now();
              return lastKnown;
            }
          } catch (_) {}
        }
        final activePos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
          ),
        ).timeout(const Duration(milliseconds: 2500));
        _lastResolvedPosition = activePos;
        _lastPositionAt = DateTime.now();
        return activePos;
      }
    } catch (_) {}
    final fb = defaultFallbackPosition();
    _lastResolvedPosition = fb;
    _lastPositionAt = DateTime.now();
    return fb;
  }

  String _nearbyCacheKey(
    Position position,
    String normalizedCat,
    double radiusInMeters,
  ) =>
      '${position.latitude.toStringAsFixed(2)}_${position.longitude.toStringAsFixed(2)}_${normalizedCat.toLowerCase()}_${radiusInMeters.toInt()}';

  /// Immediately inspects memory and persisted caches without network I/O blocking.
  Future<CachedPlacesSnapshot?> peekCachedNearby({
    required Position position,
    required String categoryType,
    double radiusInMeters = 10000,
  }) async {
    final sw = Stopwatch()..start();
    final normalizedCat = categoryType.trim();
    final catKey = normalizedCat.toLowerCase();
    final cacheKey = _nearbyCacheKey(position, normalizedCat, radiusInMeters);

    final mem = _nearbyCache[cacheKey] ?? _categoryFallbackCache[catKey];
    if (mem != null && mem.places.isNotEmpty) {
      _recomputeDistances(mem.places, position);
      sw.stop();
      return CachedPlacesSnapshot(
        places: List<NearbyPlace>.unmodifiable(mem.places),
        cachedAt: mem.cachedAt,
        providerName: mem.providerName,
        isFresh: mem.isFresh,
        cacheLookupMs: sw.elapsedMilliseconds,
      );
    }

    final persisted = await _loadPersistedPlaces(cacheKey, catKey);
    if (persisted != null && persisted.places.isNotEmpty) {
      _recomputeDistances(persisted.places, position);
      _nearbyCache[cacheKey] = persisted;
      _categoryFallbackCache[catKey] = persisted;
      sw.stop();
      return CachedPlacesSnapshot(
        places: List<NearbyPlace>.unmodifiable(persisted.places),
        cachedAt: persisted.cachedAt,
        providerName: persisted.providerName,
        isFresh: persisted.isFresh,
        cacheLookupMs: sw.elapsedMilliseconds,
      );
    }
    return null;
  }

  /// Immediately inspects cached text search results for instant UI display.
  Future<CachedPlacesSnapshot?> peekCachedSearch({
    required String query,
    required Position currentPosition,
    String categoryType = 'All',
  }) async {
    final sw = Stopwatch()..start();
    final trimmed = query.trim();
    if (trimmed.isEmpty) return null;
    final catLower = categoryType.toLowerCase();
    final qLower = trimmed.toLowerCase();
    final searchTerm =
        categoryType != 'All' && !qLower.contains(catLower.replaceAll('s', ''))
        ? '$trimmed $categoryType'
        : trimmed;
    final cacheKey =
        '${searchTerm.toLowerCase()}_${currentPosition.latitude.toStringAsFixed(2)}_${currentPosition.longitude.toStringAsFixed(2)}';

    final mem = _searchCache[cacheKey];
    if (mem != null && mem.places.isNotEmpty) {
      _recomputeDistances(mem.places, currentPosition);
      sw.stop();
      return CachedPlacesSnapshot(
        places: List<NearbyPlace>.unmodifiable(mem.places),
        cachedAt: mem.cachedAt,
        providerName: mem.providerName,
        isFresh: mem.isFresh,
        cacheLookupMs: sw.elapsedMilliseconds,
      );
    }

    final persisted = await _loadPersistedPlaces(
      'search_$cacheKey',
      'search_${categoryType.toLowerCase()}',
    );
    if (persisted != null && persisted.places.isNotEmpty) {
      _recomputeDistances(persisted.places, currentPosition);
      _searchCache[cacheKey] = persisted;
      sw.stop();
      return CachedPlacesSnapshot(
        places: List<NearbyPlace>.unmodifiable(persisted.places),
        cachedAt: persisted.cachedAt,
        providerName: persisted.providerName,
        isFresh: persisted.isFresh,
        cacheLookupMs: sw.elapsedMilliseconds,
      );
    }
    return null;
  }

  Future<List<NearbyPlace>> getNearbyPlaces({
    required Position position,
    required String categoryType,
    double radiusInMeters = 8000,
    bool forceRefresh = false,
    OsmRequestToken? cancelToken,
  }) async {
    if (_isDisposed) return const [];
    if (cancelToken?.isCancelled == true) {
      throw const OsmPlacesCancelledException();
    }

    final sw = Stopwatch()..start();
    final normalizedCat = categoryType.trim();
    final catKey = normalizedCat.toLowerCase();
    final cacheKey = _nearbyCacheKey(position, normalizedCat, radiusInMeters);

    final cached = _nearbyCache[cacheKey];
    if (!forceRefresh && cached != null && cached.isFresh) {
      sw.stop();
      lastResultFromCache = true;
      lastCachedAt = cached.cachedAt;
      lastProviderName = cached.providerName;
      lastLoadDurationMs = sw.elapsedMilliseconds;
      return cached.places;
    }

    final existingInFlight = _inFlightNearby[cacheKey];
    if (existingInFlight != null) {
      debugPrint(
        '[OsmPlacesService] Joining in-flight OSM request for $cacheKey',
      );
      final joined = await _raceWithCancel(existingInFlight, cancelToken);
      sw.stop();
      lastLoadDurationMs = sw.elapsedMilliseconds;
      return joined;
    }

    final future = _executeNearbyDiscovery(
      position: position,
      normalizedCat: normalizedCat,
      catKey: catKey,
      cacheKey: cacheKey,
      radiusInMeters: radiusInMeters,
      forceRefresh: forceRefresh,
      cancelToken: cancelToken,
    );

    _inFlightNearby[cacheKey] = future;
    try {
      final result = await future;
      sw.stop();
      lastLoadDurationMs = sw.elapsedMilliseconds;
      return result;
    } catch (e) {
      sw.stop();
      lastLoadDurationMs = sw.elapsedMilliseconds;
      rethrow;
    } finally {
      _inFlightNearby.remove(cacheKey);
    }
  }

  Future<T> _raceWithCancel<T>(Future<T> future, OsmRequestToken? cancelToken) {
    if (cancelToken == null) return future;
    if (cancelToken.isCancelled) {
      return Future<T>.error(const OsmPlacesCancelledException());
    }
    final completer = Completer<T>();
    final sub = cancelToken.onCancel.then((_) {
      if (!completer.isCompleted) {
        completer.completeError(const OsmPlacesCancelledException());
      }
    });
    // ignore: unawaited_futures
    sub;
    future.then(
      (val) {
        if (!completer.isCompleted) completer.complete(val);
      },
      onError: (Object err, StackTrace st) {
        if (!completer.isCompleted) completer.completeError(err, st);
      },
    );
    return completer.future;
  }

  void _checkNotCancelled(OsmRequestToken? cancelToken) {
    if (_isDisposed || cancelToken?.isCancelled == true) {
      throw const OsmPlacesCancelledException();
    }
  }

  Future<List<NearbyPlace>> _executeNearbyDiscovery({
    required Position position,
    required String normalizedCat,
    required String catKey,
    required String cacheKey,
    required double radiusInMeters,
    bool forceRefresh = false,
    OsmRequestToken? cancelToken,
  }) async {
    _checkNotCancelled(cancelToken);

    final query = _buildOverpassQuery(
      lat: position.latitude,
      lon: position.longitude,
      radiusMeters: radiusInMeters.toInt().clamp(1000, 50000),
      category: normalizedCat,
    );

    Object? primaryFailure;
    List<NearbyPlace>? liveResults;
    String providerName = 'OpenStreetMap Overpass';

    // Stage 1: Overpass mirrors with strict JSON + error body validation.
    try {
      final decoded = await _fetchOverpassWithFailover(
        query,
        forceRefresh: forceRefresh,
        cancelToken: cancelToken,
      );
      final elements = decoded['elements'] as List<dynamic>? ?? const [];
      liveResults = _parseOverpassElements(
        elements: elements,
        position: position,
        normalizedCat: normalizedCat,
      );
    } on OsmPlacesCancelledException {
      rethrow;
    } catch (e) {
      primaryFailure = e;
      _checkNotCancelled(cancelToken);
    }

    // Stage 2: Fail over automatically to live OSM Photon GeoJSON (CORS-enabled).
    if (liveResults == null && _enablePhotonFallback) {
      _checkNotCancelled(cancelToken);
      try {
        final photonPlaces = await _fetchNearbyViaPhoton(
          position: position,
          normalizedCat: normalizedCat,
          radiusInMeters: radiusInMeters,
          cancelToken: cancelToken,
        );
        if (photonPlaces.isNotEmpty) {
          liveResults = photonPlaces;
          providerName = 'OpenStreetMap (Photon)';
        }
      } on OsmPlacesCancelledException {
        rethrow;
      } catch (photonErr) {
        debugPrint('[OsmPlacesService] Photon fallback failed: $photonErr');
      }
    }

    if (liveResults != null) {
      final now = DateTime.now();
      final entry = _CachedPlaces(liveResults, now, providerName: providerName);
      _nearbyCache[cacheKey] = entry;
      if (liveResults.isNotEmpty) {
        _categoryFallbackCache[catKey] = entry;
        await _persistPlaces(cacheKey, catKey, liveResults, now, providerName);
      }
      lastResultFromCache = false;
      lastCachedAt = now;
      lastProviderName = providerName;
      return liveResults;
    }

    // Stage 3: Stale memory cache or persisted SharedPreferences cache.
    _checkNotCancelled(cancelToken);
    final memoryFallback =
        _nearbyCache[cacheKey] ?? _categoryFallbackCache[catKey];
    if (memoryFallback != null && memoryFallback.places.isNotEmpty) {
      _recomputeDistances(memoryFallback.places, position);
      lastResultFromCache = true;
      lastCachedAt = memoryFallback.cachedAt;
      lastProviderName = memoryFallback.providerName;
      debugPrint(
        '[OsmPlacesService] Live servers unavailable ($primaryFailure). '
        'Serving ${memoryFallback.places.length} cached places from ${memoryFallback.cachedAt.toIso8601String()}.',
      );
      return memoryFallback.places;
    }

    final persisted = await _loadPersistedPlaces(cacheKey, catKey);
    if (persisted != null && persisted.places.isNotEmpty) {
      _recomputeDistances(persisted.places, position);
      _nearbyCache[cacheKey] = persisted;
      _categoryFallbackCache[catKey] = persisted;
      lastResultFromCache = true;
      lastCachedAt = persisted.cachedAt;
      lastProviderName = persisted.providerName;
      debugPrint(
        '[OsmPlacesService] Serving ${persisted.places.length} persisted places from ${persisted.cachedAt.toIso8601String()}.',
      );
      return persisted.places;
    }

    if (primaryFailure is OsmPlacesException) throw primaryFailure;
    throw const OsmPlacesException(
      'Live map servers are temporarily busy. Please check your connection and tap Retry.',
    );
  }

  List<NearbyPlace> _parseOverpassElements({
    required List<dynamic> elements,
    required Position position,
    required String normalizedCat,
  }) {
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
      } catch (_) {}
    }

    places.sort((a, b) => a.distanceInKm.compareTo(b.distanceInKm));
    return places.take(25).toList();
  }

  void _recomputeDistances(List<NearbyPlace> places, Position position) {
    for (final p in places) {
      p.distanceInKm = haversineDistanceKm(
        position.latitude,
        position.longitude,
        p.latitude,
        p.longitude,
      );
    }
    places.sort((a, b) => a.distanceInKm.compareTo(b.distanceInKm));
  }

  Future<Map<String, dynamic>> _fetchOverpassWithFailover(
    String query, {
    bool forceRefresh = false,
    OsmRequestToken? cancelToken,
  }) async {
    int? lastStatusCode;
    Object? lastError;

    if (forceRefresh) {
      // Explicit user Retry clears transient cooldowns so healthy mirrors recover immediately.
      _mirrorCooldownUntil.removeWhere(
        (ep, _) => !_permanentCooldownMirrors.contains(ep),
      );
    }

    final now = DateTime.now();
    final activeEndpoints = <String>[];
    final transientCooling = <String>[];
    final permanentCooling = <String>[];

    final candidateOrder = <String>[
      if (_lastHealthyOverpassEndpoint != null &&
          _overpassEndpoints.contains(_lastHealthyOverpassEndpoint))
        _lastHealthyOverpassEndpoint!,
      ..._overpassEndpoints,
    ];
    final seenCandidates = <String>{};
    for (final ep in candidateOrder) {
      if (!seenCandidates.add(ep)) continue;
      final until = _mirrorCooldownUntil[ep];
      if (_retryDelay > Duration.zero && until != null && until.isAfter(now)) {
        if (_permanentCooldownMirrors.contains(ep)) {
          permanentCooling.add(ep);
        } else {
          transientCooling.add(ep);
        }
      } else {
        _mirrorCooldownUntil.remove(ep);
        _permanentCooldownMirrors.remove(ep);
        activeEndpoints.add(ep);
      }
    }

    // Never lock out Overpass on transient errors: always try active mirrors
    // first, then any transiently cooled mirrors sorted by earliest expiry.
    transientCooling.sort((a, b) {
      final ua = _mirrorCooldownUntil[a] ?? now;
      final ub = _mirrorCooldownUntil[b] ?? now;
      return ua.compareTo(ub);
    });
    final orderedEndpoints = <String>[
      ...activeEndpoints,
      ...transientCooling,
      if (activeEndpoints.isEmpty && transientCooling.isEmpty)
        ...permanentCooling,
    ];

    // Fail-fast timeout allows healthy Overpass mirrors (typically 2-9s) to succeed
    // while bounding hung endpoints cleanly.
    final mirrorTimeout =
        (_enablePhotonFallback &&
            _timeout == _defaultTimeout &&
            _overpassFailFastTimeout < _timeout)
        ? _overpassFailFastTimeout
        : _timeout;

    for (final endpoint in orderedEndpoints) {
      _checkNotCancelled(cancelToken);
      final uri = Uri.parse(endpoint).replace(queryParameters: {'data': query});
      final startedAt = DateTime.now();

      for (int attempt = 0; attempt < 2; attempt++) {
        _checkNotCancelled(cancelToken);
        await _enforceOverpassRateLimit(uri.host, cancelToken);
        try {
          http.Response response = await _raceWithCancel(
            _client.get(uri, headers: _osmHeaders).timeout(mirrorTimeout),
            cancelToken,
          );

          // If mirror rejects long GET URL or requires POST, retry once via form-encoded POST.
          if (response.statusCode == 405 || response.statusCode == 414) {
            _checkNotCancelled(cancelToken);
            response = await _raceWithCancel(
              _client
                  .post(
                    Uri.parse(endpoint),
                    headers: {
                      ..._osmHeaders,
                      'Content-Type': 'application/x-www-form-urlencoded',
                    },
                    body: 'data=${Uri.encodeQueryComponent(query)}',
                  )
                  .timeout(mirrorTimeout),
              cancelToken,
            );
          }

          if (response.statusCode == 200) {
            final validated = _validateOverpassJsonBody(
              endpoint,
              response.body,
            );
            _mirrorCooldownUntil.remove(endpoint);
            _permanentCooldownMirrors.remove(endpoint);
            _lastHealthyOverpassEndpoint = endpoint;
            final elapsedMs = DateTime.now()
                .difference(startedAt)
                .inMilliseconds;
            debugPrint(
              '[OsmPlacesService] Overpass succeeded via $endpoint in ${elapsedMs}ms (attempt ${attempt + 1})',
            );
            return validated;
          }

          lastStatusCode = response.statusCode;
          lastError = 'HTTP ${response.statusCode}';
          debugPrint(
            '[OsmPlacesService] Overpass $endpoint failed with HTTP ${response.statusCode} (attempt ${attempt + 1}/2)',
          );

          if (_forbiddenStatusCodes.contains(response.statusCode)) {
            if (_retryDelay > Duration.zero) {
              _mirrorCooldownUntil[endpoint] = DateTime.now().add(
                _forbiddenCooldownDuration,
              );
            }
            break;
          }

          if (_retryableStatusCodes.contains(response.statusCode) &&
              attempt == 0) {
            final delay = _computeBackoffDelay(
              attempt: attempt,
              retryAfterHeader: response.headers['retry-after'],
              isRateLimit: response.statusCode == 429,
            );
            if (delay > Duration.zero) {
              await _raceWithCancel(Future.delayed(delay), cancelToken);
            }
            continue;
          }
          if (_retryDelay > Duration.zero) {
            _mirrorCooldownUntil[endpoint] = DateTime.now().add(
              response.statusCode == 429
                  ? _mirrorCooldownDuration
                  : _transientCooldownDuration,
            );
          }
          break;
        } on OsmPlacesCancelledException {
          rethrow;
        } on _OverpassResponseError catch (e) {
          lastError = e.message;
          debugPrint(
            '[OsmPlacesService] Overpass $endpoint returned invalid/error HTTP 200 payload: ${e.message}',
          );
          if (_retryDelay > Duration.zero) {
            if (e.permanent) {
              _permanentCooldownMirrors.add(endpoint);
              _mirrorCooldownUntil[endpoint] = DateTime.now().add(
                _mirrorCooldownDuration,
              );
            } else {
              _mirrorCooldownUntil[endpoint] = DateTime.now().add(
                _transientCooldownDuration,
              );
            }
          }
          break;
        } on TimeoutException catch (e) {
          lastError = e;
          debugPrint(
            '[OsmPlacesService] Overpass $endpoint timed out after ${mirrorTimeout.inSeconds}s (attempt ${attempt + 1}/2)',
          );
          if (_retryDelay > Duration.zero) {
            _mirrorCooldownUntil[endpoint] = DateTime.now().add(
              _transientCooldownDuration,
            );
          }
          if (orderedEndpoints.length > 1 || _enablePhotonFallback) {
            break;
          }
          if (attempt == 0) {
            final delay = _computeBackoffDelay(attempt: attempt);
            if (delay > Duration.zero) {
              await _raceWithCancel(Future.delayed(delay), cancelToken);
            }
            continue;
          }
          break;
        } catch (e) {
          lastError = e;
          debugPrint(
            '[OsmPlacesService] Overpass $endpoint error (attempt ${attempt + 1}/2): $e',
          );
          _checkNotCancelled(cancelToken);
          if (_retryDelay > Duration.zero) {
            _mirrorCooldownUntil[endpoint] = DateTime.now().add(
              _transientCooldownDuration,
            );
          }
          break;
        }
      }
    }

    if (lastStatusCode != null &&
        _forbiddenStatusCodes.contains(lastStatusCode)) {
      throw OsmPlacesException(
        'OpenStreetMap server denied access (HTTP $lastStatusCode). Please try again shortly.',
        statusCode: lastStatusCode,
      );
    }
    if (lastStatusCode == 429) {
      throw const OsmPlacesException(
        'OpenStreetMap rate limit reached (HTTP 429). Please wait a moment and tap Retry.',
        statusCode: 429,
      );
    }
    if (lastStatusCode != null &&
        _retryableStatusCodes.contains(lastStatusCode)) {
      throw OsmPlacesException(
        'OpenStreetMap servers are temporarily overloaded (HTTP $lastStatusCode). Please try again shortly.',
        statusCode: lastStatusCode,
      );
    }
    if (lastError is TimeoutException) {
      throw const OsmPlacesException(
        'OpenStreetMap request timed out. Please check your connection and tap Retry.',
      );
    }
    throw OsmPlacesException(
      'Unable to reach OpenStreetMap servers (${lastError ?? 'network error'}). Please try again.',
      statusCode: lastStatusCode,
    );
  }

  /// Validates that an HTTP 200 Overpass payload is actually valid Overpass JSON
  /// and NOT an XHTML error (`OSM3S Response`) or JSON ban/runtime error object.
  Map<String, dynamic> _validateOverpassJsonBody(
    String endpoint,
    String rawBody,
  ) {
    final trimmed = rawBody.trimLeft();
    if (trimmed.isEmpty) {
      throw const _OverpassResponseError('Empty Overpass response body');
    }
    if (trimmed.startsWith('<')) {
      final isBrokenDb =
          trimmed.contains('open64') ||
          trimmed.contains('osm3s_osm_base') ||
          trimmed.contains('OSM3S Response');
      throw _OverpassResponseError(
        isBrokenDb
            ? 'Mirror returned OSM3S XML/HTML database error'
            : 'Mirror returned HTML instead of JSON',
        permanent: isBrokenDb,
      );
    }

    final dynamic decoded = json.decode(trimmed);
    if (decoded is! Map<String, dynamic>) {
      throw const _OverpassResponseError('Unexpected JSON root type');
    }

    final errorField = decoded['error']?.toString().trim();
    if (errorField != null && errorField.isNotEmpty) {
      final lower = errorField.toLowerCase();
      final isPermanent =
          lower.contains('permanently banned') ||
          lower.contains('forbidden') ||
          lower.contains('blocked');
      throw _OverpassResponseError(errorField, permanent: isPermanent);
    }

    final remarkField = decoded['remark']?.toString().trim();
    final hasElements = decoded['elements'] is List;
    final elementsList = hasElements ? (decoded['elements'] as List) : const [];
    if (remarkField != null &&
        remarkField.isNotEmpty &&
        (!hasElements ||
            elementsList.isEmpty ||
            remarkField.toLowerCase().contains('runtime error'))) {
      throw _OverpassResponseError('Overpass remark: $remarkField');
    }
    if (!hasElements) {
      throw const _OverpassResponseError(
        'Overpass JSON missing elements array',
      );
    }

    return decoded;
  }

  Duration _computeBackoffDelay({
    required int attempt,
    String? retryAfterHeader,
    bool isRateLimit = false,
  }) {
    if (_retryDelay == Duration.zero) return Duration.zero;
    if (retryAfterHeader != null) {
      final seconds = int.tryParse(retryAfterHeader.trim());
      if (seconds != null && seconds > 0) {
        return Duration(seconds: seconds.clamp(1, 10));
      }
    }
    final baseMs =
        (_retryDelay.inMilliseconds * (1 << attempt) * (isRateLimit ? 2 : 1))
            .clamp(0, 8000);
    final jitterFactor = 0.85 + (_jitterRandom.nextDouble() * 0.30);
    return Duration(
      milliseconds: (baseMs * jitterFactor).round().clamp(0, 9000),
    );
  }

  /// Queries OpenStreetMap Photon GeoJSON API scoped to a local bounding box.
  Future<List<NearbyPlace>> _fetchNearbyViaPhoton({
    required Position position,
    required String normalizedCat,
    required double radiusInMeters,
    OsmRequestToken? cancelToken,
  }) async {
    _checkNotCancelled(cancelToken);
    final c = normalizedCat.toLowerCase();
    final lat = position.latitude;
    final lon = position.longitude;
    final deltaLat = (radiusInMeters / 111000.0).clamp(0.03, 0.35);
    final cosLat = math.cos(lat * (math.pi / 180)).abs().clamp(0.2, 1.0);
    final deltaLon = (deltaLat / cosLat).clamp(0.03, 0.35);
    final bbox =
        '${(lon - deltaLon).toStringAsFixed(4)},${(lat - deltaLat).toStringAsFixed(4)},'
        '${(lon + deltaLon).toStringAsFixed(4)},${(lat + deltaLat).toStringAsFixed(4)}';

    List<Future<List<NearbyPlace>>> specs;
    if (c == 'all') {
      specs = [
        _queryPhotonCategory(
          query: 'hospital',
          osmTags: const ['amenity:hospital', 'amenity:clinic'],
          categoryLabel: 'All',
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 8,
          cancelToken: cancelToken,
        ),
        _queryPhotonCategory(
          query: 'temple',
          osmTags: const ['amenity:place_of_worship'],
          categoryLabel: 'All',
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 8,
          cancelToken: cancelToken,
        ),
        _queryPhotonCategory(
          query: 'restaurant',
          osmTags: const ['amenity:restaurant', 'amenity:cafe'],
          categoryLabel: 'All',
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 8,
          cancelToken: cancelToken,
        ),
        _queryPhotonCategory(
          query: 'office',
          osmTags: const [
            'office:government',
            'amenity:townhall',
            'amenity:courthouse',
            'amenity:post_office',
          ],
          categoryLabel: 'All',
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 8,
          cancelToken: cancelToken,
        ),
      ];
    } else if (c.contains('hospital') || c.contains('clinic')) {
      specs = [
        _queryPhotonCategory(
          query: c.contains('clinic') ? 'clinic' : 'hospital',
          osmTags: const ['amenity:hospital', 'amenity:clinic'],
          categoryLabel: normalizedCat,
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 20,
          cancelToken: cancelToken,
        ),
      ];
    } else if (c.contains('temple') || c.contains('worship')) {
      specs = [
        _queryPhotonCategory(
          query: 'temple',
          osmTags: const ['amenity:place_of_worship'],
          categoryLabel: normalizedCat,
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 20,
          cancelToken: cancelToken,
        ),
      ];
    } else if (c.contains('restaurant') || c.contains('dining')) {
      specs = [
        _queryPhotonCategory(
          query: 'restaurant',
          osmTags: const ['amenity:restaurant', 'amenity:cafe'],
          categoryLabel: normalizedCat,
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 20,
          cancelToken: cancelToken,
        ),
      ];
    } else if (c.contains('bank')) {
      specs = [
        _queryPhotonCategory(
          query: 'bank',
          osmTags: const ['amenity:bank'],
          categoryLabel: normalizedCat,
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 20,
          cancelToken: cancelToken,
        ),
      ];
    } else if (c.contains('bus')) {
      specs = [
        _queryPhotonCategory(
          query: 'terminus',
          osmTags: const ['amenity:bus_station'],
          categoryLabel: normalizedCat,
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 15,
          cancelToken: cancelToken,
        ),
        _queryPhotonCategory(
          query: 'bus',
          osmTags: const ['amenity:bus_station'],
          categoryLabel: normalizedCat,
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 10,
          cancelToken: cancelToken,
        ),
      ];
    } else if (c.contains('college') || c.contains('university')) {
      specs = [
        _queryPhotonCategory(
          query: 'college',
          osmTags: const ['amenity:college', 'amenity:university'],
          categoryLabel: normalizedCat,
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 20,
          cancelToken: cancelToken,
        ),
      ];
    } else {
      specs = [
        _queryPhotonCategory(
          query: 'office',
          osmTags: const [
            'office:government',
            'amenity:townhall',
            'amenity:courthouse',
            'amenity:post_office',
          ],
          categoryLabel: normalizedCat,
          lat: lat,
          lon: lon,
          bbox: bbox,
          limit: 20,
          cancelToken: cancelToken,
        ),
      ];
    }

    final batches = await _raceWithCancel(Future.wait(specs), cancelToken);
    final merged = <NearbyPlace>[];
    final seenNames = <String>{};
    for (final batch in batches) {
      for (final p in batch) {
        if (!seenNames.add(p.name.toLowerCase())) continue;
        p.distanceInKm = haversineDistanceKm(lat, lon, p.latitude, p.longitude);
        merged.add(p);
      }
    }
    merged.sort((a, b) => a.distanceInKm.compareTo(b.distanceInKm));
    return merged.take(25).toList();
  }

  Future<List<NearbyPlace>> _queryPhotonCategory({
    required String query,
    required List<String> osmTags,
    required String categoryLabel,
    required double lat,
    required double lon,
    required String bbox,
    int limit = 20,
    OsmRequestToken? cancelToken,
  }) async {
    _checkNotCancelled(cancelToken);
    final base = Uri.parse(_photonSearchUrl);
    final pairs = <String>[
      'q=${Uri.encodeQueryComponent(query)}',
      'lat=${lat.toStringAsFixed(5)}',
      'lon=${lon.toStringAsFixed(5)}',
      'bbox=${Uri.encodeQueryComponent(bbox)}',
      'limit=$limit',
      for (final tag in osmTags) 'osm_tag=${Uri.encodeQueryComponent(tag)}',
    ];
    final uri = base.replace(query: pairs.join('&'));

    final response = await _raceWithCancel(
      _client.get(uri, headers: _osmHeaders).timeout(_timeout),
      cancelToken,
    );
    if (response.statusCode != 200) {
      throw OsmPlacesException(
        'Photon lookup failed (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final decoded = json.decode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const OsmPlacesException('Invalid Photon response payload.');
    }
    final features = decoded['features'] as List<dynamic>? ?? const [];
    final places = <NearbyPlace>[];
    for (final raw in features) {
      try {
        places.add(
          NearbyPlace.fromPhotonJson(
            raw as Map<String, dynamic>,
            categoryLabel,
          ),
        );
      } catch (_) {}
    }
    return places;
  }

  /// Debounced 450ms wrapper around [searchPlacesByText] for live search boxes.
  Future<List<NearbyPlace>> searchPlacesByTextDebounced({
    required String query,
    required Position currentPosition,
    String categoryType = 'All',
    OsmRequestToken? cancelToken,
  }) {
    _debounceTimer?.cancel();
    if (_pendingSearchCompleter != null &&
        !_pendingSearchCompleter!.isCompleted) {
      _pendingSearchCompleter!.complete(const []);
    }
    if (_isDisposed || cancelToken?.isCancelled == true) {
      return Future.value(const []);
    }

    final completer = Completer<List<NearbyPlace>>();
    _pendingSearchCompleter = completer;

    _debounceTimer = Timer(_searchDebounceDuration, () async {
      if (_isDisposed || cancelToken?.isCancelled == true) {
        if (!completer.isCompleted) completer.complete(const []);
        return;
      }
      try {
        final results = await searchPlacesByText(
          query: query,
          currentPosition: currentPosition,
          categoryType: categoryType,
          cancelToken: cancelToken,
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
    bool forceRefresh = false,
    OsmRequestToken? cancelToken,
  }) async {
    if (_isDisposed) return const [];
    _checkNotCancelled(cancelToken);

    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) return [];

    final sw = Stopwatch()..start();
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
        forceRefresh: forceRefresh,
        cancelToken: cancelToken,
      );
    }

    final searchTerm =
        categoryType != 'All' && !qLower.contains(catLower.replaceAll('s', ''))
        ? '$trimmedQuery $categoryType'
        : trimmedQuery;

    final cacheKey =
        '${searchTerm.toLowerCase()}_${currentPosition.latitude.toStringAsFixed(2)}_${currentPosition.longitude.toStringAsFixed(2)}';
    final cached = _searchCache[cacheKey];
    if (!forceRefresh && cached != null && cached.isFresh) {
      sw.stop();
      lastResultFromCache = true;
      lastCachedAt = cached.cachedAt;
      lastProviderName = cached.providerName;
      lastLoadDurationMs = sw.elapsedMilliseconds;
      return cached.places;
    }

    final existingInFlight = _inFlightSearch[cacheKey];
    if (existingInFlight != null) {
      debugPrint(
        '[OsmPlacesService] Joining in-flight OSM search for "$searchTerm"',
      );
      final joined = await _raceWithCancel(existingInFlight, cancelToken);
      sw.stop();
      lastLoadDurationMs = sw.elapsedMilliseconds;
      return joined;
    }

    final future = _executeTextSearch(
      trimmedQuery: trimmedQuery,
      searchTerm: searchTerm,
      categoryType: categoryType,
      cacheKey: cacheKey,
      currentPosition: currentPosition,
      cancelToken: cancelToken,
    );

    _inFlightSearch[cacheKey] = future;
    try {
      final result = await future;
      sw.stop();
      lastLoadDurationMs = sw.elapsedMilliseconds;
      return result;
    } catch (_) {
      sw.stop();
      lastLoadDurationMs = sw.elapsedMilliseconds;
      rethrow;
    } finally {
      _inFlightSearch.remove(cacheKey);
    }
  }

  Future<void> _enforceOverpassRateLimit(
    String host,
    OsmRequestToken? cancelToken,
  ) async {
    if (_retryDelay < const Duration(milliseconds: 100)) return;
    final last = _lastOverpassRequestByHost[host];
    if (last != null) {
      final elapsed = DateTime.now().difference(last);
      if (elapsed < _overpassMinInterval) {
        await _raceWithCancel(
          Future.delayed(_overpassMinInterval - elapsed),
          cancelToken,
        );
      }
    }
    _lastOverpassRequestByHost[host] = DateTime.now();
  }

  Future<void> _enforceNominatimRateLimit({
    OsmRequestToken? cancelToken,
  }) async {
    if (_retryDelay == Duration.zero) return;
    final last = _lastNominatimRequestAt;
    if (last != null) {
      final elapsed = DateTime.now().difference(last);
      if (elapsed < _nominatimMinInterval) {
        await _raceWithCancel(
          Future.delayed(_nominatimMinInterval - elapsed),
          cancelToken,
        );
      }
    }
    _lastNominatimRequestAt = DateTime.now();
  }

  Future<List<NearbyPlace>> _executeTextSearch({
    required String trimmedQuery,
    required String searchTerm,
    required String categoryType,
    required String cacheKey,
    required Position currentPosition,
    OsmRequestToken? cancelToken,
  }) async {
    _checkNotCancelled(cancelToken);
    final lat = currentPosition.latitude;
    final lon = currentPosition.longitude;
    const delta = 0.45;
    final viewbox =
        '${lon - delta},${lat + delta},${lon + delta},${lat - delta}';

    Future<List<NearbyPlace>> runNominatim({required bool bounded}) async {
      final nomCool = _nominatimCooldownUntil;
      if (_enablePhotonFallback &&
          _retryDelay > Duration.zero &&
          nomCool != null &&
          nomCool.isAfter(DateTime.now())) {
        throw const OsmPlacesException('Nominatim in cooldown.');
      }
      await _enforceNominatimRateLimit(cancelToken: cancelToken);
      _checkNotCancelled(cancelToken);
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
      final nomTimeout = _timeout < const Duration(milliseconds: 3500)
          ? _timeout
          : const Duration(milliseconds: 3500);
      for (int attempt = 0; attempt < 2; attempt++) {
        _checkNotCancelled(cancelToken);
        try {
          final resp = await _raceWithCancel<http.Response>(
            _client.get(uri, headers: _osmHeaders).timeout(nomTimeout),
            cancelToken,
          );
          response = resp;
          if (resp.statusCode == 200) break;
          lastStatus = resp.statusCode;
          debugPrint(
            '[OsmPlacesService] Nominatim failed with HTTP ${resp.statusCode} (attempt ${attempt + 1}/2)',
          );
          if (_retryableStatusCodes.contains(resp.statusCode) &&
              attempt == 0 &&
              (!_enablePhotonFallback || _retryDelay == Duration.zero)) {
            final delay = _computeBackoffDelay(
              attempt: attempt,
              retryAfterHeader: resp.headers['retry-after'],
              isRateLimit: resp.statusCode == 429,
            );
            if (delay > Duration.zero) {
              await _raceWithCancel(Future.delayed(delay), cancelToken);
            }
            continue;
          }
          if (_retryDelay > Duration.zero) {
            _nominatimCooldownUntil = DateTime.now().add(
              _mirrorCooldownDuration,
            );
          }
          throw OsmPlacesException(
            'Search service unavailable (HTTP $lastStatus). Please retry.',
            statusCode: lastStatus,
          );
        } on TimeoutException {
          if (_retryDelay > Duration.zero) {
            _nominatimCooldownUntil = DateTime.now().add(
              _mirrorCooldownDuration,
            );
          }
          rethrow;
        }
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

    Future<List<NearbyPlace>> runPhotonTextSearch() async {
      final bbox =
          '${(lon - 0.35).toStringAsFixed(4)},${(lat - 0.35).toStringAsFixed(4)},'
          '${(lon + 0.35).toStringAsFixed(4)},${(lat + 0.35).toStringAsFixed(4)}';
      final places = await _queryPhotonCategory(
        query: searchTerm,
        osmTags: const [],
        categoryLabel: categoryType == 'All' ? 'All' : categoryType,
        lat: lat,
        lon: lon,
        bbox: bbox,
        limit: 20,
        cancelToken: cancelToken,
      );
      _recomputeDistances(places, currentPosition);
      return places;
    }

    try {
      var results = await runNominatim(bounded: true);
      if (results.isEmpty) {
        _checkNotCancelled(cancelToken);
        results = await runNominatim(bounded: false);
      }
      if (results.isEmpty && _enablePhotonFallback) {
        _checkNotCancelled(cancelToken);
        results = await runPhotonTextSearch();
      }
      final now = DateTime.now();
      _searchCache[cacheKey] = _CachedPlaces(
        results,
        now,
        providerName: 'OpenStreetMap Search',
      );
      if (results.isNotEmpty) {
        await _persistPlaces(
          'search_$cacheKey',
          'search_${categoryType.toLowerCase()}',
          results,
          now,
          'OpenStreetMap Search',
        );
      }
      lastResultFromCache = false;
      lastCachedAt = now;
      lastProviderName = 'OpenStreetMap Search';
      return results;
    } on OsmPlacesCancelledException {
      rethrow;
    } catch (e) {
      _checkNotCancelled(cancelToken);

      if (_enablePhotonFallback) {
        try {
          final photonResults = await runPhotonTextSearch();
          if (photonResults.isNotEmpty) {
            final now = DateTime.now();
            _searchCache[cacheKey] = _CachedPlaces(
              photonResults,
              now,
              providerName: 'OpenStreetMap (Photon)',
            );
            await _persistPlaces(
              'search_$cacheKey',
              'search_${categoryType.toLowerCase()}',
              photonResults,
              now,
              'OpenStreetMap (Photon)',
            );
            lastResultFromCache = false;
            lastCachedAt = now;
            lastProviderName = 'OpenStreetMap (Photon)';
            return photonResults;
          }
        } on OsmPlacesCancelledException {
          rethrow;
        } catch (photonErr) {
          debugPrint(
            '[OsmPlacesService] Photon text search failed: $photonErr',
          );
        }
      }

      final stale =
          _searchCache[cacheKey] ??
          await _loadPersistedPlaces(
            'search_$cacheKey',
            'search_${categoryType.toLowerCase()}',
          );
      if (stale != null && stale.places.isNotEmpty) {
        _recomputeDistances(stale.places, currentPosition);
        lastResultFromCache = true;
        lastCachedAt = stale.cachedAt;
        lastProviderName = stale.providerName;
        return stale.places;
      }

      if (e is OsmPlacesException) rethrow;
      if (e is TimeoutException) {
        throw const OsmPlacesException(
          'Location search timed out. Please tap Retry.',
        );
      }
      debugPrint('[OsmPlacesService] Search error: $e');
      throw const OsmPlacesException(
        'Could not complete search right now. Check your connection and tap Retry.',
      );
    }
  }

  Future<void> _persistPlaces(
    String cacheKey,
    String catKey,
    List<NearbyPlace> places,
    DateTime cachedAt,
    String providerName,
  ) async {
    if (!_enablePersistentCache) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = json.encode({
        'cachedAt': cachedAt.toIso8601String(),
        'provider': providerName,
        'places': places.map((p) => p.toJson()).toList(),
      });
      await prefs.setString('$_persistedNearbyPrefix$cacheKey', payload);
      await prefs.setString('$_persistedNearbyPrefix$catKey', payload);
    } catch (_) {}
  }

  Future<_CachedPlaces?> _loadPersistedPlaces(
    String cacheKey,
    String catKey,
  ) async {
    if (!_enablePersistentCache) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw =
          prefs.getString('$_persistedNearbyPrefix$cacheKey') ??
          prefs.getString('$_persistedNearbyPrefix$catKey');
      if (raw == null || raw.isEmpty) return null;
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final cachedAt =
          DateTime.tryParse(decoded['cachedAt']?.toString() ?? '') ??
          DateTime.now();
      final provider = decoded['provider']?.toString() ?? 'OpenStreetMap Cache';
      final list = (decoded['places'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((m) => NearbyPlace.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      if (list.isEmpty) return null;
      return _CachedPlaces(list, cachedAt, providerName: provider);
    } catch (_) {
      return null;
    }
  }

  /// Reverse geocodes coordinates using Nominatim for city/locality display.
  Future<String> reverseGeocodeArea(double lat, double lon) async {
    if (_isDisposed) return 'Nearby';
    try {
      await _enforceNominatimRateLimit();
      final uri = Uri.parse(ApiConfig.nominatimReverseUrl).replace(
        queryParameters: {
          'lat': lat.toString(),
          'lon': lon.toString(),
          'format': 'jsonv2',
        },
      );
      final response = await _client
          .get(uri, headers: _osmHeaders)
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final address = data['address'] as Map<String, dynamic>? ?? {};
        final area =
            address['suburb'] ??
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
      filterBuffer.write(
        'nwr["public_transport"="station"](around:$radiusMeters,$lat,$lon);',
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

    // Tight timeout + 16 MiB memory allowance + quadtile-ordered center tags only.
    return '[out:json][timeout:10][maxsize:16777216];(${filterBuffer.toString()});out tags center qt 25;';
  }

  String _inferCategoryFromNominatim(Map<String, dynamic> raw, String query) {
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
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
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
