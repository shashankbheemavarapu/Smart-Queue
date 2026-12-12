import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_queue/core/responsive/responsive_text.dart';
import 'package:smart_queue/models/booking_model.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/models/place_details.dart';
import 'package:smart_queue/models/queue_token_model.dart';
import 'package:smart_queue/models/restaurant_mock.dart';
import 'package:smart_queue/models/temple_booking_mock.dart';
import 'package:smart_queue/screens/auth/login_screen.dart';
import 'package:smart_queue/screens/services/appointment_booking_screen.dart';
import 'package:smart_queue/screens/services/bus_pass_screen.dart';
import 'package:smart_queue/screens/services/dining_queue_confirmation_screen.dart';
import 'package:smart_queue/screens/services/place_details_screen.dart';
import 'package:smart_queue/screens/services/restaurant_details_screen.dart';
import 'package:smart_queue/screens/services/services_screen.dart';
import 'package:smart_queue/screens/services/temple_details_screen.dart';
import 'package:smart_queue/services/api_service.dart';
import 'package:smart_queue/services/notification_service.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/theme/app_theme.dart';

Position _mockPos() => Position(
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    OsmPlacesService.clearCacheForTest();
    SharedPreferences.setMockInitialValues({});
  });

  group('P1 - Hospitals, Temples & Restaurants Real Data & Guards', () {
    test(
      'ApiService.getDoctors returns empty list rather than fabricated doctors offline',
      () async {
        final doctors = await ApiService.getDoctors('node/123');
        expect(doctors, isEmpty);
      },
    );

    test(
      'NearbyPlace.fromOverpassJson avoids inventing fake star ratings or review counts',
      () {
        final place = NearbyPlace.fromOverpassJson({
          'type': 'node',
          'id': 9001,
          'lat': 13.08,
          'lon': 80.27,
          'tags': {'name': 'Govt General Hospital', 'amenity': 'hospital'},
        }, 'Hospitals');
        expect(place.rating, 0.0);
        expect(place.userRatingsTotal, 0);
        expect(place.estimatedCrowdLevel, contains('Est.'));
      },
    );

    test('BookingModel persists individual restaurant pre-order cartItems', () {
      final now = DateTime(2026, 12, 10, 12, 0);
      final booking = BookingModel(
        bookingId: 'b_cart',
        userId: 'u_1',
        placeId: 'rest_1',
        placeName: 'Murugan Idli Shop',
        bookingType: 'restaurant_table',
        tierOrTable: 'Pre-Order (2 items)',
        bookingDate: now,
        timeSlot: 'Next Available',
        partySize: 2,
        tokenNumber: 'R-3',
        status: 'confirmed',
        amount: 220,
        cartItems: const [
          {'name': 'Ghee Roast', 'price': 120.0, 'qty': 1},
          {'name': 'Filter Coffee', 'price': 50.0, 'qty': 2},
        ],
        createdAt: now,
      );
      final map = booking.toFirestore();
      expect(map['cartItems'], isA<List>());
      expect((map['cartItems'] as List).length, 2);
    });

    testWidgets(
      'TempleDetailsScreen displays Reference Guide and Live Queue status',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: TempleDetailsScreen(temple: mockTemples.first),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Reference Guide'), findsOneWidget);
        expect(find.textContaining('Live Queue:'), findsOneWidget);
      },
    );

    testWidgets(
      'RestaurantDetailsScreen exposes Table Type, Party Size & Slot controls',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: RestaurantDetailsScreen(restaurant: mockRestaurants.first),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Table Selection & Reference Status'), findsOneWidget);
        expect(find.text('2-Seater'), findsOneWidget);
        expect(find.text('4-Seater'), findsOneWidget);
        expect(find.text('Family Table'), findsOneWidget);
      },
    );

    testWidgets(
      'DiningQueueConfirmationScreen renders cart items before submit',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: DiningQueueConfirmationScreen(
              restaurant: mockRestaurants.first,
              cartItems: [
                {'item': mockRestaurants.first.starters.first, 'qty': 2},
              ],
              totalPrice: mockRestaurants.first.starters.first.price * 2,
            ),
          ),
        );
        await tester.pump();
        expect(find.textContaining('Confirm Pre-Order'), findsOneWidget);
        expect(
          find.textContaining(mockRestaurants.first.starters.first.name),
          findsOneWidget,
        );
      },
    );
  });

  group('P1 - Government Offices & Bus Pass Services', () {
    testWidgets('ServicesScreen respects initialCategory Govt Office', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ServicesScreen(
              currentPosition: _mockPos(),
              initialCategory: 'Govt Office',
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Govt Office'), findsWidgets);
    });

    testWidgets(
      'PlaceDetailsScreen shows Civic Service Desk & Document Checklist for Govt Office',
      (tester) async {
        final govtPlace = NearbyPlace(
          placeId: 'node/777',
          name: 'Chennai Central RTO',
          address: 'Anna Nagar, Chennai',
          latitude: 13.085,
          longitude: 80.21,
          rating: 0.0,
          userRatingsTotal: 0,
          openNow: true,
          category: 'Govt Office',
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: PlaceDetailsScreen(place: govtPlace),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Select Service Desk & Checklist'), findsOneWidget);
        expect(find.text('RTO / Driving License'), findsOneWidget);
        expect(find.text('Required Documents'), findsOneWidget);
      },
    );

    testWidgets(
      'AppointmentBookingScreen displays serviceType & checklist cleanly',
      (tester) async {
        final govtDetails = PlaceDetails.fromNearbyPlace(
          NearbyPlace(
            placeId: 'node/777',
            name: 'Chennai Central RTO',
            address: 'Anna Nagar, Chennai',
            latitude: 13.085,
            longitude: 80.21,
            rating: 0.0,
            userRatingsTotal: 0,
            openNow: true,
            category: 'Govt Office',
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: AppointmentBookingScreen(
              place: govtDetails,
              serviceType: 'RTO / Driving License',
              documentChecklist: const ['Original Aadhaar', 'Form 1A'],
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Service: RTO / Driving License'), findsOneWidget);
        expect(find.text('• Original Aadhaar'), findsOneWidget);
      },
    );

    testWidgets(
      'BusPassScreen discovers bus depots, shows guidance & saves renewal reminders',
      (tester) async {
        final mockService = OsmPlacesService(
          httpClient: MockClient((_) async {
            return http.Response(
              '{"elements":[{"type":"node","id":501,"lat":13.08,"lon":80.27,"tags":{"name":"Koyambedu Bus Terminus","amenity":"bus_station"}}]}',
              200,
            );
          }),
        );
        addTearDown(mockService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: BusPassScreen(placesService: mockService),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Bus Pass Services'), findsOneWidget);
        expect(find.text('Required Documents Checklist'), findsOneWidget);
        expect(find.text('Renewal Date Tracker'), findsOneWidget);
        expect(find.textContaining('Informational Guidance'), findsOneWidget);

        await tester.ensureVisible(find.text('Add Reminder'));
        await tester.tap(find.text('Add Reminder'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save Reminder'));
        await tester.pumpAndSettle();
        expect(find.text('Student Pass'), findsWidgets);
      },
    );
  });

  group('P1/P2 - UI/UX Overflow & Notifications', () {
    testWidgets(
      'LoginScreen has zero overflow at 1.5x text scale after entrance animation across 360 and 1280 widths',
      (tester) async {
        for (final w in [360.0, 1280.0]) {
          await tester.binding.setSurfaceSize(Size(w, 840));
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.5)),
                child: ResponsiveTextScale(child: child!),
              ),
              home: const LoginScreen(),
            ),
          );
          await tester.pump(const Duration(milliseconds: 1400));
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow at width $w',
          );
        }
        await tester.binding.setSurfaceSize(null);
      },
    );

    test('NotificationService broadcasts in-app alerts cleanly', () async {
      final received = <NotificationPayload>[];
      final sub = NotificationService.instance.messages.listen(received.add);
      addTearDown(sub.cancel);

      NotificationService.instance.emitInAppAlert(
        title: 'Turn Approaching',
        body: '2 spots ahead',
        kind: 'turn_alert',
      );
      // Duplicate emission with identical key should be suppressed cleanly.
      NotificationService.instance.emitInAppAlert(
        title: 'Turn Approaching',
        body: '2 spots ahead',
        kind: 'turn_alert',
      );
      await Future<void>.delayed(Duration.zero);
      expect(received, hasLength(1));
      expect(received.first.title, 'Turn Approaching');
      expect(received.first.kind, 'turn_alert');
    });

    test(
      'QueueTokenModel wait calculation scales with position and service mins',
      () {
        final q = QueueDocumentModel(
          placeId: 'p1',
          rawPlaceId: 'node/1',
          placeName: 'Test Venue',
          category: 'Govt Office',
          prefix: 'G',
          lastIssuedNumber: 5,
          nowServingNumber: 2,
          waitingCount: 3,
          avgServiceMinutes: 6,
          lastUpdated: DateTime(2026, 12, 10),
        );
        expect(q.estimatedWaitingMinutes, 18);
      },
    );

    test(
      'TempleBookingMock.fromNearbyPlace keeps verified OSM metadata without fake prices',
      () {
        final place = NearbyPlace(
          placeId: 'node/55123',
          name: 'Kapaleeshwarar Temple',
          address: 'Mylapore, Chennai',
          latitude: 13.0338,
          longitude: 80.2699,
          rating: 0.0,
          userRatingsTotal: 0,
          openNow: true,
          category: 'Temple',
          phoneNumber: '+91 44 2464 1670',
          website: null,
          openingHours: null,
          hasVerifiedHours: false,
          facilities: const [],
          distanceInKm: 3.4,
        );
        final temple = TempleBookingMock.fromNearbyPlace(place);
        expect(temple.isReferenceSchedule, isFalse);
        expect(temple.latitude, 13.0338);
        expect(temple.longitude, 80.2699);
        expect(temple.distanceKm, 3.4);
        expect(temple.phoneNumber, '+91 44 2464 1670');
        expect(temple.specialEntryPrice, 'Not available');
        expect(temple.openingTime, 'Not available');
        expect(temple.status, 'HOURS N/A');
      },
    );

    testWidgets(
      'Live TempleDetailsScreen renders OSM Verified card and Not available placeholders',
      (tester) async {
        final place = NearbyPlace(
          placeId: 'node/55124',
          name: 'Vadapalani Murugan Temple',
          address: 'Vadapalani, Chennai',
          latitude: 13.0522,
          longitude: 80.2136,
          rating: 0.0,
          userRatingsTotal: 0,
          openNow: true,
          category: 'Temple',
          hasVerifiedHours: false,
          facilities: const [],
          distanceInKm: 5.1,
        );
        final temple = TempleBookingMock.fromNearbyPlace(place);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: TempleDetailsScreen(temple: temple),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('OSM Verified'), findsOneWidget);
        expect(find.text('Reference Guide'), findsNothing);
        expect(find.textContaining('Not available'), findsWidgets);
      },
    );

    test(
      'ApiService.computeDashboardStatsFromLists aggregates totals accurately',
      () {
        final now = DateTime(2026, 12, 10);
        final token = QueueTokenModel(
          tokenId: 't1',
          tokenNumber: 'H-4',
          userId: 'u1',
          patientName: 'Test User',
          placeId: 'node/1',
          rawPlaceId: 'node/1',
          placeName: 'Apollo Hospital',
          category: 'Hospital',
          queueType: 'General',
          positionNumber: 2,
          status: 'waiting',
          isEmergency: false,
          estimatedWaitMinutes: 15,
          createdAt: now,
        );
        final booking = BookingModel(
          bookingId: 'b1',
          userId: 'u1',
          placeId: 'node/2',
          placeName: 'Sri Kapaleeshwarar',
          bookingType: 'temple_darshan',
          tierOrTable: 'Free Darshan',
          bookingDate: now,
          timeSlot: '08:00 AM',
          partySize: 2,
          tokenNumber: 'D-1',
          status: 'confirmed',
          amount: 0,
          createdAt: now,
        );
        final stats = ApiService.computeDashboardStatsFromLists(
          tokens: [token],
          appointments: const [],
          bookings: [booking],
        );
        expect(stats['queues_joined'], 2);
        expect(stats['time_saved_minutes'], 30);
        expect(stats['most_visited'], 'Hospital');
      },
    );
  });
}
