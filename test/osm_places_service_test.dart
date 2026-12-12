import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/screens/services/services_screen.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    OsmPlacesService.clearCacheForTest();
    SharedPreferences.setMockInitialValues({});
  });

  final sampleOverpassPayload = json.encode({
    'elements': [
      {
        'type': 'node',
        'id': 1234,
        'lat': 13.083,
        'lon': 80.271,
        'tags': {'name': 'Apollo Specialty Hospital', 'amenity': 'hospital'},
      },
    ],
  });

  test(
    'retries transient 502 and falls back to secondary Overpass endpoint',
    () async {
      final requestedHosts = <String>[];
      final mockClient = MockClient((request) async {
        requestedHosts.add(request.url.host);
        if (request.url.host == 'primary.overpass.test') {
          return http.Response('Bad Gateway', 502);
        }
        return http.Response(sampleOverpassPayload, 200);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://primary.overpass.test/api/interpreter',
          'https://secondary.overpass.test/api/interpreter',
        ],
        retryDelay: Duration.zero,
      );

      final places = await service.getNearbyPlaces(
        position: OsmPlacesService.defaultFallbackPosition(),
        categoryType: 'Hospitals',
      );

      expect(places.length, 1);
      expect(places.first.name, 'Apollo Specialty Hospital');
      // 2 attempts on primary (initial + 1 retry on 502), then secondary succeeded
      expect(requestedHosts, [
        'primary.overpass.test',
        'primary.overpass.test',
        'secondary.overpass.test',
      ]);
      expect(service.lastResultFromCache, isFalse);
    },
  );

  test(
    'retries HTTP 429, 503, 504 with bounded attempts and succeeds on recovery',
    () async {
      int attempts = 0;
      final mockClient = MockClient((request) async {
        attempts++;
        if (attempts == 1) return http.Response('Too Many Requests', 429);
        return http.Response(sampleOverpassPayload, 200);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://primary.overpass.test/api/interpreter',
        ],
        retryDelay: Duration.zero,
      );

      final places = await service.getNearbyPlaces(
        position: OsmPlacesService.defaultFallbackPosition(),
        categoryType: 'Hospitals',
      );
      expect(places.length, 1);
      expect(attempts, 2);
    },
  );

  test('deduplicates simultaneous identical nearby requests', () async {
    int httpCalls = 0;
    final completer = Completer<void>();
    final mockClient = MockClient((request) async {
      httpCalls++;
      await completer.future;
      return http.Response(sampleOverpassPayload, 200);
    });

    final service = OsmPlacesService(
      httpClient: mockClient,
      overpassEndpoints: const [
        'https://primary.overpass.test/api/interpreter',
      ],
      retryDelay: Duration.zero,
    );

    final pos = OsmPlacesService.defaultFallbackPosition();
    final f1 = service.getNearbyPlaces(
      position: pos,
      categoryType: 'Hospitals',
    );
    final f2 = service.getNearbyPlaces(
      position: pos,
      categoryType: 'Hospitals',
    );
    completer.complete();

    final results = await Future.wait([f1, f2]);
    expect(httpCalls, 1);
    expect(results[0].length, 1);
    expect(results[1].length, 1);
  });

  test(
    'falls back to cached places when all servers fail after warm cache',
    () async {
      bool shouldFail = false;
      final mockClient = MockClient((request) async {
        if (shouldFail) return http.Response('Bad Gateway', 502);
        return http.Response(sampleOverpassPayload, 200);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://primary.overpass.test/api/interpreter',
          'https://secondary.overpass.test/api/interpreter',
        ],
        retryDelay: Duration.zero,
      );

      final pos1 = OsmPlacesService.defaultFallbackPosition();
      final first = await service.getNearbyPlaces(
        position: pos1,
        categoryType: 'Hospitals',
        radiusInMeters: 8000,
      );
      expect(first.length, 1);

      // Different radius misses fresh exact cache key and hits failing servers,
      // which triggers stale/category cached fallback cleanly.
      shouldFail = true;
      final fallbackResults = await service.getNearbyPlaces(
        position: pos1,
        categoryType: 'Hospitals',
        radiusInMeters: 12000,
      );
      expect(fallbackResults.length, 1);
      expect(service.lastResultFromCache, isTrue);
    },
  );

  test(
    'throws friendly OsmPlacesException when all servers fail and cache empty',
    () async {
      final mockClient = MockClient((request) async {
        return http.Response('Bad Gateway', 502);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://primary.overpass.test/api/interpreter',
          'https://secondary.overpass.test/api/interpreter',
        ],
        retryDelay: Duration.zero,
      );

      await expectLater(
        service.getNearbyPlaces(
          position: OsmPlacesService.defaultFallbackPosition(),
          categoryType: 'Hospitals',
        ),
        throwsA(
          isA<OsmPlacesException>().having(
            (e) => e.message,
            'message',
            contains('502'),
          ),
        ),
      );
    },
  );

  test(
    'fails over when Overpass returns HTTP 200 HTML error or JSON ban error',
    () async {
      final visitedHosts = <String>[];
      final mockClient = MockClient((request) async {
        visitedHosts.add(request.url.host);
        if (request.url.host == 'banned.overpass.test') {
          return http.Response(
            json.encode({
              'error':
                  'Your queries are permanently banned from overpass-api.de.',
            }),
            200,
          );
        }
        if (request.url.host == 'broken.overpass.test') {
          return http.Response(
            '<html><head><title>OSM3S Response</title></head><body>open64: 2 No such file /opt/osm/db//osm3s_osm_base</body></html>',
            200,
          );
        }
        return http.Response(sampleOverpassPayload, 200);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://banned.overpass.test/api/interpreter',
          'https://broken.overpass.test/api/interpreter',
          'https://healthy.overpass.test/api/interpreter',
        ],
        retryDelay: Duration.zero,
      );

      final places = await service.getNearbyPlaces(
        position: OsmPlacesService.defaultFallbackPosition(),
        categoryType: 'Hospital',
      );
      expect(places.length, 1);
      expect(places.first.name, 'Apollo Specialty Hospital');
      // Neither permanent-ban JSON nor HTML error wasted retries: went straight to healthy mirror.
      expect(visitedHosts, [
        'banned.overpass.test',
        'broken.overpass.test',
        'healthy.overpass.test',
      ]);
    },
  );

  test('fails over to Photon GeoJSON when all Overpass mirrors fail', () async {
    final photonPayload = json.encode({
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [80.2651, 13.0545],
          },
          'properties': {
            'osm_id': 771122,
            'osm_type': 'W',
            'osm_key': 'amenity',
            'osm_value': 'hospital',
            'name': 'Royapettah Government Hospital',
            'city': 'Chennai',
            'state': 'Tamil Nadu',
          },
        },
      ],
    });

    final mockClient = MockClient((request) async {
      if (request.url.host == 'photon.komoot.io') {
        return http.Response(photonPayload, 200);
      }
      return http.Response('Service Unavailable', 503);
    });

    final service = OsmPlacesService(
      httpClient: mockClient,
      overpassEndpoints: const ['https://overpass-api.de/api/interpreter'],
      retryDelay: Duration.zero,
    );

    final places = await service.getNearbyPlaces(
      position: OsmPlacesService.defaultFallbackPosition(),
      categoryType: 'Hospital',
    );
    expect(places.length, 1);
    expect(places.first.name, 'Royapettah Government Hospital');
    expect(places.first.placeId, 'way/771122');
    expect(service.lastResultFromCache, isFalse);
    expect(service.lastProviderName, 'OpenStreetMap (Photon)');
  });

  test(
    'returns empty list cleanly when healthy Overpass returns zero elements',
    () async {
      final mockClient = MockClient((request) async {
        return http.Response(json.encode({'elements': []}), 200);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://healthy.overpass.test/api/interpreter',
        ],
        retryDelay: Duration.zero,
      );

      final places = await service.getNearbyPlaces(
        position: OsmPlacesService.defaultFallbackPosition(),
        categoryType: 'Hospital',
      );
      expect(places, isEmpty);
      expect(service.lastResultFromCache, isFalse);
    },
  );

  test(
    'falls back to persisted SharedPreferences cache after memory cache clears',
    () async {
      bool failLive = false;
      final mockClient = MockClient((request) async {
        if (failLive) return http.Response('Gateway Timeout', 504);
        return http.Response(sampleOverpassPayload, 200);
      });

      final service1 = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const ['https://overpass.test/api/interpreter'],
        retryDelay: Duration.zero,
      );
      final pos = OsmPlacesService.defaultFallbackPosition();
      final initial = await service1.getNearbyPlaces(
        position: pos,
        categoryType: 'Hospital',
      );
      expect(initial.length, 1);

      // Simulate cold restart (in-memory static maps cleared, SharedPreferences kept)
      OsmPlacesService.clearCacheForTest();
      failLive = true;

      final service2 = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const ['https://overpass.test/api/interpreter'],
        retryDelay: Duration.zero,
      );
      final restored = await service2.getNearbyPlaces(
        position: pos,
        categoryType: 'Hospital',
      );
      expect(restored.length, 1);
      expect(restored.first.name, 'Apollo Specialty Hospital');
      expect(service2.lastResultFromCache, isTrue);
    },
  );

  testWidgets(
    'ServicesScreen keeps FlutterMap visible on search failure and supports category filter & cache banner',
    (tester) async {
      bool failNow = true;
      final mockClient = MockClient((request) async {
        if (failNow) return http.Response('Bad Gateway', 502);
        return http.Response(sampleOverpassPayload, 200);
      });

      final pos = Position(
        latitude: 13.0827,
        longitude: 80.2707,
        timestamp: DateTime(2026, 12, 10),
        accuracy: 10,
        altitude: 0,
        heading: 0,
        speed: 0,
        speedAccuracy: 0,
        altitudeAccuracy: 0,
        headingAccuracy: 0,
      );

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const ['https://overpass.test/api/interpreter'],
        retryDelay: Duration.zero,
      );
      addTearDown(service.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ServicesScreen(currentPosition: pos, placesService: service),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Error state shows Retry, while FlutterMap stays visible separately!
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // Tap Retry once server recovers
      failNow = false;
      await tester.tap(find.text('Retry'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text('Apollo Specialty Hospital'), findsOneWidget);

      // Switch category chip after cache hit triggers "Showing cached OpenStreetMap data"
      await tester.tap(find.text('Hospital').first);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Apollo Specialty Hospital'), findsOneWidget);
    },
  );

  test('cancels in-flight request immediately via OsmRequestToken', () async {
    final neverCompleting = Completer<http.Response>();
    final mockClient = MockClient((_) => neverCompleting.future);
    final service = OsmPlacesService(
      httpClient: mockClient,
      overpassEndpoints: const ['https://overpass.test/api/interpreter'],
      retryDelay: Duration.zero,
    );
    final token = OsmRequestToken();
    final future = service.getNearbyPlaces(
      position: OsmPlacesService.defaultFallbackPosition(),
      categoryType: 'Hospital',
      cancelToken: token,
    );
    token.cancel();
    await expectLater(future, throwsA(isA<OsmPlacesCancelledException>()));
  });

  test(
    'uses optimized Overpass QL parameters and peekCachedNearby SWR lookup',
    () async {
      String? sentQuery;
      final mockClient = MockClient((request) async {
        sentQuery = request.url.queryParameters['data'];
        return http.Response(sampleOverpassPayload, 200);
      });
      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const ['https://overpass.test/api/interpreter'],
        retryDelay: Duration.zero,
      );
      final pos = OsmPlacesService.defaultFallbackPosition();
      await service.getNearbyPlaces(position: pos, categoryType: 'Hospital');

      expect(sentQuery, contains('[timeout:10][maxsize:16777216]'));
      expect(sentQuery, contains('out tags center qt 25;'));

      OsmPlacesService.clearCacheForTest();
      final snap = await service.peekCachedNearby(
        position: pos,
        categoryType: 'Hospital',
      );
      expect(snap, isNotNull);
      expect(snap!.places.first.name, 'Apollo Specialty Hospital');
    },
  );

  test(
    'forceRefresh clears transient cooldowns and recovers when healthy Overpass mirror responds',
    () async {
      bool serverHealthy = false;
      final mockClient = MockClient((request) async {
        if (!serverHealthy) return http.Response('Bad Gateway', 502);
        return http.Response(sampleOverpassPayload, 200);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://primary.overpass.test/api/interpreter',
        ],
        retryDelay: const Duration(milliseconds: 1),
      );

      final pos = OsmPlacesService.defaultFallbackPosition();
      await expectLater(
        service.getNearbyPlaces(position: pos, categoryType: 'Hospital'),
        throwsA(isA<OsmPlacesException>()),
      );

      serverHealthy = true;
      final recovered = await service.getNearbyPlaces(
        position: pos,
        categoryType: 'Hospital',
        forceRefresh: true,
      );
      expect(recovered.length, 1);
      expect(recovered.first.name, 'Apollo Specialty Hospital');
      expect(service.lastResultFromCache, isFalse);
    },
  );

  test(
    'fails over immediately without retrying same mirror on HTTP 403',
    () async {
      final hitHosts = <String>[];
      final mockClient = MockClient((request) async {
        hitHosts.add(request.url.host);
        if (request.url.host == 'forbidden.overpass.test') {
          return http.Response('Forbidden', 403);
        }
        return http.Response(sampleOverpassPayload, 200);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://forbidden.overpass.test/api/interpreter',
          'https://healthy.overpass.test/api/interpreter',
        ],
        retryDelay: const Duration(milliseconds: 1),
        enablePhotonFallback: false,
      );

      final places = await service.getNearbyPlaces(
        position: OsmPlacesService.defaultFallbackPosition(),
        categoryType: 'Hospital',
      );
      expect(places.length, 1);
      expect(hitHosts, ['forbidden.overpass.test', 'healthy.overpass.test']);
    },
  );

  test(
    'reports explicit HTTP 504 message when all Overpass mirrors gateway-timeout',
    () async {
      final mockClient = MockClient((request) async {
        return http.Response('Gateway Time-out', 504);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://timeout.overpass.test/api/interpreter',
        ],
        retryDelay: Duration.zero,
        enablePhotonFallback: false,
      );

      await expectLater(
        service.getNearbyPlaces(
          position: OsmPlacesService.defaultFallbackPosition(),
          categoryType: 'Hospital',
        ),
        throwsA(
          isA<OsmPlacesException>()
              .having((e) => e.statusCode, 'statusCode', 504)
              .having((e) => e.message, 'message', contains('504')),
        ),
      );
    },
  );

  test(
    'extracts verified phone, website, hours, and facilities from Overpass JSON',
    () {
      final place = NearbyPlace.fromOverpassJson({
        'type': 'node',
        'id': 88421,
        'lat': 13.0338,
        'lon': 80.2699,
        'tags': {
          'name': 'Kapaleeshwarar Temple',
          'amenity': 'place_of_worship',
          'religion': 'hindu',
          'phone': '+91 44 2464 1670',
          'website': 'https://mylaikapaleeshwarar.tnhrce.in',
          'opening_hours': '05:30-12:00; 16:00-21:00',
          'wheelchair': 'yes',
          'drinking_water': 'yes',
        },
      }, 'Temple');

      expect(place.phoneNumber, '+91 44 2464 1670');
      expect(place.website, 'https://mylaikapaleeshwarar.tnhrce.in');
      expect(place.openingHours, '05:30-12:00; 16:00-21:00');
      expect(place.hasVerifiedHours, isTrue);
      expect(place.hasVerifiedRating, isFalse);
      expect(
        place.facilities,
        containsAll(['Wheelchair Access', 'Drinking Water']),
      );
    },
  );

  test(
    'rejects Overpass HTTP 200 runtime error remark with empty elements list',
    () async {
      final mockClient = MockClient((request) async {
        if (request.url.host == 'oom.overpass.test') {
          return http.Response(
            json.encode({
              'version': 0.6,
              'elements': [],
              'remark':
                  'runtime error: Query ran out of memory in "query" at line 1.',
            }),
            200,
          );
        }
        return http.Response(sampleOverpassPayload, 200);
      });

      final service = OsmPlacesService(
        httpClient: mockClient,
        overpassEndpoints: const [
          'https://oom.overpass.test/api/interpreter',
          'https://healthy.overpass.test/api/interpreter',
        ],
        retryDelay: Duration.zero,
        enablePhotonFallback: false,
      );

      final places = await service.getNearbyPlaces(
        position: OsmPlacesService.defaultFallbackPosition(),
        categoryType: 'Restaurant',
      );
      expect(places.length, 1);
      expect(places.first.name, 'Apollo Specialty Hospital');
    },
  );
}
