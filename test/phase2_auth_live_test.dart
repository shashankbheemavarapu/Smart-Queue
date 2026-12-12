import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_queue/models/booking_model.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/models/queue_token_model.dart';
import 'package:smart_queue/repositories/booking_repository.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/screens/auth/login_screen.dart';
import 'package:smart_queue/screens/auth/signup_screen.dart';
import 'package:smart_queue/services/auth_service.dart';
import 'package:smart_queue/theme/app_theme.dart';

void main() {
  group('AuthService error mapping', () {
    test('maps FirebaseAuthException codes to friendly messages', () {
      expect(
        AuthService.mapAuthError(FirebaseAuthException(code: 'wrong-password')),
        contains('Incorrect'),
      );
      expect(
        AuthService.mapAuthError(FirebaseAuthException(code: 'user-not-found')),
        contains('No account'),
      );
      expect(
        AuthService.mapAuthError(
          FirebaseAuthException(code: 'email-already-in-use'),
        ),
        contains('already exists'),
      );
      expect(
        AuthService.mapAuthError(FirebaseAuthException(code: 'weak-password')),
        contains('at least 6'),
      );
      expect(
        AuthService.mapAuthError(
          FirebaseAuthException(code: 'popup-closed-by-user'),
        ),
        contains('closed'),
      );
      expect(
        AuthService.mapAuthError(
          FirebaseAuthException(code: 'network-request-failed'),
        ),
        contains('Network'),
      );
    });
  });

  group('Repositories and OSM models', () {
    test('QueueRepository.docIdFor replaces slashes safely', () {
      expect(QueueRepository.docIdFor('node/123456'), 'node_123456');
      expect(QueueRepository.docIdFor('way/9988'), 'way_9988');
    });

    test('NearbyPlace.fromOverpassJson infers category for All queries', () {
      final hospital = NearbyPlace.fromOverpassJson({
        'type': 'node',
        'id': 101,
        'lat': 13.08,
        'lon': 80.27,
        'tags': {'name': 'City Hospital', 'amenity': 'hospital'},
      }, 'All');
      expect(hospital.category, 'Hospital');

      final temple = NearbyPlace.fromOverpassJson({
        'type': 'node',
        'id': 102,
        'lat': 13.09,
        'lon': 80.28,
        'tags': {
          'name': 'Kapaleeshwarar Temple',
          'amenity': 'place_of_worship',
        },
      }, 'All');
      expect(temple.category, 'Temple');

      final restaurant = NearbyPlace.fromOverpassJson({
        'type': 'way',
        'id': 103,
        'center': {'lat': 13.07, 'lon': 80.25},
        'tags': {'name': 'Saravana Bhavan', 'amenity': 'restaurant'},
      }, 'All');
      expect(restaurant.category, 'Restaurant');
    });

    test('QueueDocumentModel and QueueTokenModel parse data cleanly', () {
      final queue = QueueDocumentModel.fromFirestore({
        'rawPlaceId': 'node/55',
        'placeName': 'Apollo Hospital',
        'category': 'Hospital',
        'prefix': 'H',
        'lastIssuedNumber': 10,
        'nowServingNumber': 4,
        'waitingCount': 6,
        'avgServiceMinutes': 5,
      }, 'node_55');

      expect(queue.nowServingToken, 'H-4');
      expect(queue.estimatedWaitingMinutes, 30);

      final token = QueueTokenModel.fromFirestore({
        'userId': 'u1',
        'placeId': 'node_55',
        'placeName': 'Apollo Hospital',
        'category': 'Hospital',
        'queueType': 'General',
        'tokenNumber': 'H-10',
        'positionNumber': 10,
        'status': 'waiting',
        'estimatedWaitMinutes': 30,
        'isEmergency': false,
        'patientName': 'Ravi',
      }, 'tok_1');
      expect(token.tokenNumber, 'H-10');
      expect(token.positionNumber, 10);

      final booking = BookingModel.fromFirestore({
        'userId': 'u1',
        'placeId': 'sample_temple',
        'placeName': 'Tirumala',
        'bookingType': 'temple_darshan',
        'tierOrTable': 'Special Darshan',
        'timeSlot': '11:00 AM',
        'partySize': 2,
        'tokenNumber': 'T-1',
        'status': 'confirmed',
        'amount': 300,
      }, 'bk_1');
      expect(booking.tokenNumber, 'T-1');
    });

    test(
      'BookingRepository validates past dates/slots and prevents duplicates',
      () {
        final now = DateTime(2026, 12, 9, 15, 0);
        expect(
          () => BookingRepository.validateBookingSlot(
            placeId: 'node/123',
            bookingDate: DateTime(2026, 12, 8),
            timeSlot: '11:00 AM',
            now: now,
          ),
          throwsA(isA<BookingException>()),
        );
        expect(
          () => BookingRepository.validateBookingSlot(
            placeId: 'node/123',
            bookingDate: DateTime(2026, 12, 9),
            timeSlot: '11:00 AM',
            now: now,
          ),
          throwsA(isA<BookingException>()),
        );
        // Future slot on the same day or tomorrow succeeds.
        BookingRepository.validateBookingSlot(
          placeId: 'node/123',
          bookingDate: DateTime(2026, 12, 9),
          timeSlot: '04:30 PM',
          now: now,
        );

        final existing = [
          BookingModel(
            bookingId: 'b1',
            userId: 'u1',
            placeId: 'node_123',
            placeName: 'Temple',
            bookingType: 'temple_darshan',
            tierOrTable: 'Special Darshan',
            bookingDate: DateTime(2026, 12, 10),
            timeSlot: '11:00 AM',
            partySize: 1,
            tokenNumber: 'T-1',
            status: 'confirmed',
            amount: 200,
            createdAt: now,
          ),
        ];
        expect(
          BookingRepository.hasDuplicateSlotBooking(
            existingBookings: existing,
            placeId: 'node/123',
            bookingType: 'temple_darshan',
            bookingDate: DateTime(2026, 12, 10),
            timeSlot: '11:00 AM',
          ),
          isTrue,
        );
        expect(
          BookingRepository.hasDuplicateSlotBooking(
            existingBookings: existing,
            placeId: 'node/123',
            bookingType: 'temple_darshan',
            bookingDate: DateTime(2026, 12, 10),
            timeSlot: '2:00 PM',
          ),
          isFalse,
        );

        expect(
          BookingRepository.friendlyErrorMessage(
            FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            ),
          ),
          contains('permission denied'),
        );
      },
    );
  });

  group('Phase 2 Auth UI', () {
    testWidgets(
      'LoginScreen exposes Phase 2 auth controls without hardcoded demo password text',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.lightTheme, home: const LoginScreen()),
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Forgot Password?'), findsOneWidget);
        expect(find.text('Sign in with Google'), findsOneWidget);
        expect(find.text('Continue as Guest'), findsOneWidget);
        expect(find.text('Try demo account'), findsOneWidget);
        expect(find.text('Create account'), findsOneWidget);
        expect(find.text('Password: demo'), findsNothing);
      },
    );

    testWidgets('SignupScreen validates required fields and terms', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.lightTheme, home: const SignupScreen()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      final createBtn = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(createBtn);
      await tester.tap(createBtn);
      await tester.pump();

      expect(
        find.text('Please enter your full name (at least 2 characters).'),
        findsOneWidget,
      );
    });
  });
}
