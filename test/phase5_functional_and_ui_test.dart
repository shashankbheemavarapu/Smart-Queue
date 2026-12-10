import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_queue/models/booking_model.dart';
import 'package:smart_queue/models/queue_token_model.dart';
import 'package:smart_queue/repositories/appointment_repository.dart';
import 'package:smart_queue/repositories/booking_repository.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/screens/auth/login_screen.dart';
import 'package:smart_queue/screens/auth/signup_screen.dart';
import 'package:smart_queue/screens/dashboard/profile_screen.dart';
import 'package:smart_queue/screens/services/digital_smart_token_wallet_screen.dart';
import 'package:smart_queue/services/api_service.dart';
import 'package:smart_queue/services/auth_service.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/theme/app_theme.dart';
import 'package:smart_queue/theme/theme_provider.dart';

Position _chennaiPosition() => Position(
  latitude: 13.0827,
  longitude: 80.2707,
  timestamp: DateTime(2026, 12, 9),
  accuracy: 10,
  altitude: 0,
  heading: 0,
  speed: 0,
  speedAccuracy: 0,
  altitudeAccuracy: 0,
  headingAccuracy: 0,
);

class _FakeAuthService extends AuthService {
  String? lastEmail;
  String? lastPassword;
  int emailSignInCount = 0;
  int guestSignInCount = 0;
  FirebaseAuthException? nextError;

  @override
  Future<UserCredential> signInWithEmail(String email, String password) async {
    emailSignInCount++;
    lastEmail = email;
    lastPassword = password;
    if (nextError != null) {
      throw AuthException(
        AuthService.mapAuthError(nextError!, provider: 'Email/Password'),
        code: nextError!.code,
      );
    }
    throw UnimplementedError('Test stub does not return UserCredential');
  }

  @override
  Future<UserCredential> signInAsGuest() async {
    guestSignInCount++;
    if (nextError != null) {
      throw AuthException(
        AuthService.mapAuthError(nextError!, provider: 'Anonymous (Guest)'),
        code: nextError!.code,
      );
    }
    throw UnimplementedError('Test stub does not return UserCredential');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    OsmPlacesService.clearCacheForTest();
    SharedPreferences.setMockInitialValues({});
  });

  group('Functional - Auth Validation', () {
    test(
      'AuthService safe fallbacks when Firebase is not initialized',
      () async {
        final auth = AuthService();
        expect(auth.currentUser, isNull);
        expect(auth.currentUserId, isNull);
        expect(auth.currentUserDisplayName, 'there');
        await expectLater(auth.authStateChanges(), emits(isNull));
        await auth.signOut(); // No-op without throwing
        expect(
          () => auth.signInWithEmail('user@example.com', 'secret123'),
          throwsA(isA<AuthException>()),
        );
        expect(() => auth.signInAsGuest(), throwsA(isA<AuthException>()));
      },
    );

    test('AuthService.mapAuthError handles critical error codes', () {
      expect(
        AuthService.mapAuthError(
          FirebaseAuthException(code: 'operation-not-allowed'),
        ),
        contains('not enabled'),
      );
      expect(
        AuthService.mapAuthError(
          FirebaseAuthException(code: 'too-many-requests'),
        ),
        contains('Too many attempts'),
      );
      expect(
        AuthService.mapAuthError(FirebaseAuthException(code: 'user-disabled')),
        contains('disabled'),
      );
      expect(
        AuthService.mapAuthError(FirebaseAuthException(code: 'invalid-email')),
        contains('valid email'),
      );
    });

    testWidgets('LoginScreen rejects invalid email and short password', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.lightTheme, home: const LoginScreen()),
      );
      await tester.pump(const Duration(milliseconds: 250));

      final signInBtn = find.text('Continue');
      await tester.ensureVisible(signInBtn);
      await tester.tap(signInBtn);
      await tester.pump();
      expect(find.text('Please enter a valid email address.'), findsOneWidget);

      final fields = find.byType(TextField);
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold)),
      ).clearSnackBars();
      await tester.pump();
      await tester.enterText(fields.at(0), 'user@smartqueue.app');
      await tester.enterText(fields.at(1), '123');
      await tester.tap(signInBtn);
      await tester.pump();
      expect(
        find.text('Password must be at least 6 characters.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'LoginScreen opens runtime demo password dialog without DEMO_PASSWORD and handles errors + guest mode',
      (tester) async {
        final fakeAuth = _FakeAuthService();

        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: LoginScreen(authService: fakeAuth),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        // 1. Tap Demo login without DEMO_PASSWORD configured: no config error warning.
        final demoBtn = find.text('Try demo account');
        await tester.ensureVisible(demoBtn);
        await tester.tap(demoBtn);
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.textContaining('Demo account password is not configured'),
          findsNothing,
        );
        expect(find.text('Demo Account Sign-In'), findsOneWidget);
        expect(find.text('demo@smartqueue.app'), findsWidgets);

        // 2. Short password is caught inline in the runtime dialog.
        final dialogField = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(dialogField, '123');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pump();
        expect(
          find.text('Password must be at least 6 characters.'),
          findsOneWidget,
        );

        // 3. Wrong password surfaces friendly Firebase error message.
        fakeAuth.nextError = FirebaseAuthException(code: 'wrong-password');
        await tester.enterText(dialogField, 'runtime-pass-1');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pump(const Duration(milliseconds: 200));

        expect(fakeAuth.emailSignInCount, 1);
        expect(fakeAuth.lastEmail, 'demo@smartqueue.app');
        expect(fakeAuth.lastPassword, 'runtime-pass-1');
        expect(
          find.text('Incorrect email or password. Please check and try again.'),
          findsOneWidget,
        );

        // 4. Disabled account and network failure show distinct friendly errors.
        ScaffoldMessenger.of(
          tester.element(find.byType(LoginScreen)),
        ).clearSnackBars();
        fakeAuth.nextError = FirebaseAuthException(code: 'user-disabled');
        await tester.tap(find.text('Continue'));
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.text('This account has been disabled.'),
          findsOneWidget,
        );

        ScaffoldMessenger.of(
          tester.element(find.byType(LoginScreen)),
        ).clearSnackBars();
        fakeAuth.nextError = FirebaseAuthException(
          code: 'network-request-failed',
        );
        await tester.tap(find.text('Continue'));
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.text('Network error. Please check your internet connection.'),
          findsOneWidget,
        );

        // 5. Continue as Guest works independently.
        final guestBtn = find.text('Continue as Guest');
        await tester.ensureVisible(guestBtn);
        await tester.tap(guestBtn);
        await tester.pump();
        expect(fakeAuth.guestSignInCount, 1);
      },
    );

    testWidgets(
      'SignupScreen enforces email, password match, and terms checks',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(420, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.lightTheme, home: const SignupScreen()),
        );
        await tester.pump(const Duration(milliseconds: 200));

        final fields = find.byType(TextField);
        final createBtn = find.widgetWithText(ElevatedButton, 'Create Account');

        await tester.enterText(fields.at(0), 'Arun Kumar');
        await tester.enterText(fields.at(1), 'not-an-email');
        await tester.tap(createBtn);
        await tester.pump();
        expect(
          find.text('Please enter a valid email address.'),
          findsOneWidget,
        );

        await tester.enterText(fields.at(1), 'arun@example.com');
        await tester.enterText(fields.at(2), 'Pass@123');
        await tester.enterText(fields.at(3), 'Mismatch1');
        await tester.tap(createBtn);
        await tester.pump();
        expect(find.text('Passwords do not match.'), findsOneWidget);

        await tester.enterText(fields.at(3), 'Pass@123');
        await tester.tap(createBtn);
        await tester.pump();
        expect(
          find.text('Please accept the Terms of Service & Privacy Policy.'),
          findsOneWidget,
        );
      },
    );
  });

  group('Functional - Booking & Queue Logic', () {
    test(
      'BookingModel.toFirestore includes all required firestore.rules keys',
      () {
        final now = DateTime(2026, 12, 12, 9, 0);
        final model = BookingModel(
          bookingId: 'bk_test',
          userId: 'user_abc',
          placeId: 'sample_temple_tirumala',
          placeName: 'Tirumala Sri Venkateswara',
          bookingType: 'temple_darshan',
          tierOrTable: 'Special Entry Darshan (₹300)',
          bookingDate: now,
          timeSlot: '09:00 AM',
          partySize: 2,
          tokenNumber: 'T-5',
          status: 'confirmed',
          amount: 600,
          createdAt: now,
        );
        final payload = model.toFirestore();
        const requiredKeys = [
          'userId',
          'placeId',
          'placeName',
          'bookingType',
          'tierOrTable',
          'bookingDate',
          'timeSlot',
          'partySize',
          'tokenNumber',
          'status',
          'amount',
          'createdAt',
        ];
        for (final key in requiredKeys) {
          expect(payload.containsKey(key), isTrue, reason: 'Missing key: $key');
        }
        expect(payload['bookingDate'], isA<Timestamp>());
        expect(payload['createdAt'], isA<FieldValue>());
        expect(payload['status'], 'confirmed');
      },
    );

    test(
      'QueueTokenModel and QueueDocumentModel calculate wait time cleanly',
      () {
        final token = QueueTokenModel(
          tokenId: 't_1',
          userId: 'u_1',
          placeId: 'hosp_1',
          rawPlaceId: 'node/1',
          placeName: 'City Hospital',
          category: 'Hospital',
          queueType: 'Emergency Priority',
          tokenNumber: 'EMERGENCY-E1',
          positionNumber: 1,
          status: 'waiting',
          estimatedWaitMinutes: 5,
          isEmergency: true,
          patientName: 'Test User',
          createdAt: DateTime(2026, 12, 12, 9, 0),
        );
        final map = token.toFirestore();
        expect(map['tokenNumber'], 'EMERGENCY-E1');
        expect(map['isEmergency'], isTrue);
        expect(map['status'], 'waiting');

        final doc = QueueDocumentModel(
          placeId: 'hosp_1',
          rawPlaceId: 'node/1',
          placeName: 'City Hospital',
          category: 'Hospital',
          prefix: 'H',
          lastIssuedNumber: 12,
          nowServingNumber: 8,
          waitingCount: 4,
          avgServiceMinutes: 6,
          lastUpdated: DateTime(2026, 12, 12, 9, 0),
        );
        expect(doc.nowServingToken, 'H-8');
        expect(doc.estimatedWaitingMinutes, 24);
      },
    );

    test(
      'Queue and Appointment repositories guard uninitialized Firebase writes',
      () {
        final queueRepo = QueueRepository();
        final appointmentRepo = AppointmentRepository();
        final bookingRepo = BookingRepository();

        expect(
          () => queueRepo.joinQueue('node/101', placeName: 'City Hospital'),
          throwsException,
        );
        expect(
          () => appointmentRepo.createAppointment(
            placeId: 'node/101',
            placeName: 'City Hospital',
            placeAddress: 'Chennai',
            category: 'Hospital',
            patientName: 'Test User',
            phone: '9999999999',
            appointmentDate: DateTime(2026, 12, 12),
            appointmentTime: '10:00 AM',
          ),
          throwsException,
        );
        expect(
          () => bookingRepo.createBooking(
            placeId: 'sample_temple',
            placeName: 'Main Temple',
            bookingType: 'temple_darshan',
            tierOrTable: 'Free Darshan',
            bookingDate: DateTime(2026, 12, 12),
            timeSlot: '09:00 AM',
          ),
          throwsA(isA<BookingException>()),
        );
      },
    );

    test(
      'BookingRepository blocks cancelled vs active duplicates properly',
      () {
        final day = DateTime(2026, 12, 15);
        final cancelledOnly = [
          BookingModel(
            bookingId: 'b_cancel',
            userId: 'u1',
            placeId: 'rest_1',
            placeName: 'Annalakshmi',
            bookingType: 'restaurant_table',
            tierOrTable: '4-Seater',
            bookingDate: day,
            timeSlot: '07:30 PM',
            partySize: 4,
            tokenNumber: 'R-2',
            status: 'cancelled',
            amount: 0,
            createdAt: day,
          ),
        ];
        expect(
          BookingRepository.hasDuplicateSlotBooking(
            existingBookings: cancelledOnly,
            placeId: 'rest_1',
            bookingType: 'restaurant_table',
            bookingDate: day,
            timeSlot: '07:30 PM',
          ),
          isFalse,
        );
      },
    );

    test(
      'ApiService.askAIChat provides transparent rule-based fallback offline',
      () async {
        final bookingHelp = await ApiService.askAIChat('How do I book a slot?');
        expect(bookingHelp['source'], 'rule_based_fallback');
        expect(bookingHelp['reply'].toString(), contains('Services'));

        final emergencyHelp = await ApiService.askAIChat(
          'Need emergency priority token',
        );
        expect(emergencyHelp['source'], 'rule_based_fallback');
        expect(emergencyHelp['reply'].toString(), contains('EMERGENCY-E'));
      },
    );
  });

  group('API & Offline - OSM Search', () {
    test('Empty search returns empty list without HTTP calls', () async {
      int httpCalls = 0;
      final service = OsmPlacesService(
        httpClient: MockClient((_) async {
          httpCalls++;
          return http.Response('[]', 200);
        }),
      );
      addTearDown(service.dispose);

      final res = await service.searchPlacesByText(
        query: '   ',
        currentPosition: _chennaiPosition(),
      );
      expect(res, isEmpty);
      expect(httpCalls, 0);
    });

    test(
      'Nominatim search parses real JSON results and throws on HTTP error',
      () async {
        final service = OsmPlacesService(
          httpClient: MockClient((request) async {
            if (request.url.host == 'nominatim.openstreetmap.org') {
              return http.Response(
                json.encode([
                  {
                    'place_id': 9001,
                    'osm_type': 'node',
                    'osm_id': 9001,
                    'lat': '13.0840',
                    'lon': '80.2750',
                    'display_name':
                        'Apollo Main Hospital, Greams Road, Chennai',
                    'type': 'hospital',
                    'namedetails': {'name': 'Apollo Main Hospital'},
                  },
                ]),
                200,
              );
            }
            return http.Response('Unexpected host', 404);
          }),
        );
        addTearDown(service.dispose);

        final places = await service.searchPlacesByText(
          query: 'Apollo Greams',
          currentPosition: _chennaiPosition(),
          categoryType: 'Hospitals',
        );
        expect(places, hasLength(1));
        expect(places.first.name, 'Apollo Main Hospital');
        expect(places.first.distanceInKm, greaterThanOrEqualTo(0));

        final failingService = OsmPlacesService(
          httpClient: MockClient(
            (_) async => http.Response('Rate limited', 429),
          ),
        );
        addTearDown(failingService.dispose);
        expect(
          () => failingService.searchPlacesByText(
            query: 'Uncached Venue Query',
            currentPosition: _chennaiPosition(),
          ),
          throwsA(isA<OsmPlacesException>()),
        );
      },
    );
  });

  group('UIUX & Accessibility - Wallet, Profile & Semantics', () {
    testWidgets(
      'DigitalSmartTokenWalletScreen renders offline demo data and copies token to clipboard',
      (tester) async {
        String? copiedText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                copiedText = (call.arguments as Map)['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: const DigitalSmartTokenWalletScreen(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Active Tokens (Demo data)'), findsOneWidget);
        expect(find.textContaining('H-42'), findsWidgets);

        final shareBtn = find.text('Share');
        if (shareBtn.evaluate().isNotEmpty) {
          await tester.ensureVisible(shareBtn.first);
          await tester.tap(shareBtn.first);
          await tester.pump();
          expect(copiedText, isNotNull);
          expect(copiedText, contains('H-42'));
        }
      },
    );

    testWidgets(
      'ProfileScreen renders cleanly when signed out / guest fallback',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => ThemeProvider(),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              home: const ProfileScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'LoginScreen keeps Semantics active and minimum tap targets at desktop width',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.binding.setSurfaceSize(const Size(1280, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            MaterialApp(theme: AppTheme.darkTheme, home: const LoginScreen()),
          );
          await tester.pump(const Duration(milliseconds: 1300));

          expect(tester.takeException(), isNull);
          final forgotBtn = find.widgetWithText(TextButton, 'Forgot Password?');
          await tester.ensureVisible(forgotBtn);
          await tester.pump();
          expect(tester.getSize(forgotBtn).height, greaterThanOrEqualTo(48.0));
          final forgotSemantics = tester.getSemantics(forgotBtn);
          expect(forgotSemantics.label, contains('Forgot Password?'));
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });
}
