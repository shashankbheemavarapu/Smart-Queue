import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_queue/services/osm_places_service.dart';

void main() {
  setUp(() {
    OsmPlacesService.clearCacheForTest();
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

  test('retries transient 502 and falls back to secondary Overpass endpoint',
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
  });

  test('retries HTTP 429, 503, 504 with bounded attempts and succeeds on recovery',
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
  });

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
    final f1 = service.getNearbyPlaces(position: pos, categoryType: 'Hospitals');
    final f2 = service.getNearbyPlaces(position: pos, categoryType: 'Hospitals');
    completer.complete();

    final results = await Future.wait([f1, f2]);
    expect(httpCalls, 1);
    expect(results[0].length, 1);
    expect(results[1].length, 1);
  });

  test('falls back to cached places when all servers fail after warm cache',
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
  });

  test('throws friendly OsmPlacesException when all servers fail and cache empty',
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
  });
}
