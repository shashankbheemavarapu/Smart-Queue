import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_queue/models/appointment_model.dart';
import 'package:smart_queue/models/queue_token_model.dart';
import 'package:smart_queue/repositories/appointment_repository.dart';
import 'package:smart_queue/repositories/booking_repository.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/screens/staff/staff_queue_console_screen.dart';
import 'package:smart_queue/services/auth_service.dart';
import 'package:smart_queue/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('P0 - Duplicate Token Prevention & Queue Math', () {
    final now = DateTime(2026, 12, 10, 10, 0);

    QueueTokenModel makeToken({
      required String id,
      required String placeId,
      required String status,
      int pos = 1,
    }) {
      return QueueTokenModel(
        tokenId: id,
        userId: 'user_1',
        placeId: placeId,
        rawPlaceId: placeId,
        placeName: 'Apollo Hospital',
        category: 'Hospital',
        queueType: 'General Consultation',
        tokenNumber: 'H-$pos',
        positionNumber: pos,
        status: status,
        estimatedWaitMinutes: 10,
        isEmergency: false,
        patientName: 'Test Patient',
        createdAt: now,
      );
    }

    test(
      'findActiveTokenForPlace blocks waiting/serving and allows after cancel/complete',
      () {
        final activeTokens = [
          makeToken(id: 't1', placeId: 'node_101', status: 'waiting', pos: 1),
        ];
        expect(
          QueueRepository.findActiveTokenForPlace(
            activeTokens,
            'node/101',
          )?.tokenId,
          't1',
        );

        final servingTokens = [
          makeToken(id: 't2', placeId: 'node_101', status: 'serving', pos: 2),
        ];
        expect(
          QueueRepository.findActiveTokenForPlace(
            servingTokens,
            'node/101',
          )?.tokenId,
          't2',
        );

        final finishedTokens = [
          makeToken(id: 't3', placeId: 'node_101', status: 'cancelled', pos: 1),
          makeToken(id: 't4', placeId: 'node_101', status: 'completed', pos: 2),
          makeToken(id: 't5', placeId: 'node_101', status: 'skipped', pos: 3),
        ];
        expect(
          QueueRepository.findActiveTokenForPlace(finishedTokens, 'node/101'),
          isNull,
        );
      },
    );

    test('decrementedWaitingCount never drops below zero', () {
      expect(QueueRepository.decrementedWaitingCount(5), 4);
      expect(QueueRepository.decrementedWaitingCount(1), 0);
      expect(QueueRepository.decrementedWaitingCount(0), 0);
    });

    test(
      'simultaneous joinQueue calls when unauthenticated fail cleanly without creating tokens',
      () async {
        final repo = QueueRepository();
        final results = await Future.wait([
          repo
              .joinQueue('node/101')
              .then((_) => 'ok', onError: (e) => 'err:$e'),
          repo
              .joinQueue('node/101')
              .then((_) => 'ok', onError: (e) => 'err:$e'),
        ]);
        expect(results, everyElement(startsWith('err:')));
      },
    );

    test('QueueDocumentModel parses queueStatus and kitchenStatus safely', () {
      final q = QueueDocumentModel.fromFirestore({
        'placeName': 'Murugan Idli',
        'category': 'Restaurant',
        'prefix': 'R',
        'lastIssuedNumber': 8,
        'nowServingNumber': 5,
        'waitingCount': 3,
        'avgServiceMinutes': 4,
        'queueStatus': 'paused',
        'kitchenStatus': 'preparing',
      }, 'rest_1');
      expect(q.queueStatus, 'paused');
      expect(q.kitchenStatus, 'preparing');
      expect(q.nowServingToken, 'R-5');
    });
  });

  group('P0 - Appointment Validation & Cancellation Guards', () {
    test(
      'AppointmentRepository rejects invalid names, phones, past dates, and duplicates',
      () {
        final now = DateTime(2026, 12, 10, 14, 0);

        expect(
          () => AppointmentRepository.validateAppointmentInput(
            placeId: 'node/55',
            patientName: 'A',
            phone: '9876543210',
            appointmentDate: DateTime(2026, 12, 11),
            appointmentTime: '10:00 AM',
            now: now,
          ),
          throwsA(isA<BookingException>()),
        );

        expect(
          () => AppointmentRepository.validateAppointmentInput(
            placeId: 'node/55',
            patientName: 'Ravi Kumar',
            phone: '123',
            appointmentDate: DateTime(2026, 12, 11),
            appointmentTime: '10:00 AM',
            now: now,
          ),
          throwsA(isA<BookingException>()),
        );

        expect(
          () => AppointmentRepository.validateAppointmentInput(
            placeId: 'node/55',
            patientName: 'Ravi Kumar',
            phone: '9876543210',
            appointmentDate: DateTime(2026, 12, 9),
            appointmentTime: '10:00 AM',
            now: now,
          ),
          throwsA(isA<BookingException>()),
        );

        // Valid future date/time passes.
        AppointmentRepository.validateAppointmentInput(
          placeId: 'node/55',
          patientName: 'Ravi Kumar',
          phone: '9876543210',
          appointmentDate: DateTime(2026, 12, 11),
          appointmentTime: '10:00 AM',
          now: now,
        );

        final existing = [
          AppointmentModel(
            appointmentId: 'a1',
            userId: 'u1',
            placeId: 'node_55',
            placeName: 'City Hospital',
            placeAddress: 'Chennai',
            category: 'Hospital',
            patientName: 'Ravi Kumar',
            phone: '9876543210',
            appointmentDate: DateTime(2026, 12, 11),
            appointmentTime: '10:00 AM',
            tokenNumber: 'H-101',
            bookingStatus: 'confirmed',
            createdAt: now,
          ),
        ];
        expect(
          AppointmentRepository.hasDuplicateAppointmentSlot(
            existing: existing,
            placeId: 'node/55',
            appointmentDate: DateTime(2026, 12, 11),
            appointmentTime: '10:00 AM',
          ),
          isTrue,
        );
        expect(
          AppointmentRepository.hasDuplicateAppointmentSlot(
            existing: existing,
            placeId: 'node/55',
            appointmentDate: DateTime(2026, 12, 11),
            appointmentTime: '11:00 AM',
          ),
          isFalse,
        );
      },
    );

    test(
      'Cancellation methods reject unauthorized / unauthenticated callers',
      () {
        final queueRepo = QueueRepository();
        final apptRepo = AppointmentRepository();
        final bookingRepo = BookingRepository();

        expect(
          () => queueRepo.cancelToken('t_1'),
          throwsA(isA<BookingException>()),
        );
        expect(
          () => apptRepo.cancelAppointment('a_1'),
          throwsA(isA<BookingException>()),
        );
        expect(
          () => bookingRepo.cancelBooking('b_1'),
          throwsA(isA<BookingException>()),
        );
      },
    );
  });

  group('P0 - Staff Authorization & Staff Queue Console', () {
    test(
      'AuthService and staff queue mutations reject unauthenticated/non-staff access',
      () async {
        final auth = AuthService();
        expect(await auth.isStaffUser(), isFalse);
        await expectLater(auth.watchIsStaff(), emits(isFalse));

        final queueRepo = QueueRepository(authService: auth);
        expect(
          () => queueRepo.callNextToken('sample_hospital_apollo'),
          throwsA(isA<BookingException>()),
        );
        expect(
          () => queueRepo.completeToken('sample_hospital_apollo', 'tok_1'),
          throwsA(isA<BookingException>()),
        );
        expect(
          () => queueRepo.skipOrCancelTokenByStaff(
            'sample_hospital_apollo',
            'tok_1',
            newStatus: 'skipped',
            reason: 'No show',
          ),
          throwsA(isA<BookingException>()),
        );
        expect(
          () => queueRepo.updateQueueControl(
            'sample_hospital_apollo',
            queueStatus: 'paused',
          ),
          throwsA(isA<BookingException>()),
        );
      },
    );

    testWidgets('StaffQueueConsoleScreen blocks unauthorized users', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: StaffQueueConsoleScreen(
            staffOverrideStream: Stream.value(false),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Staff Authorization Required'), findsOneWidget);
      expect(find.text('Call Next'), findsNothing);
    });

    testWidgets(
      'StaffQueueConsoleScreen renders Call Next, Complete, Skip/Cancel, and kitchen progression for staff',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 10, 0);
        final queues = [
          QueueDocumentModel(
            placeId: 'sample_restaurant_murugan',
            rawPlaceId: 'sample_restaurant_murugan',
            placeName: 'Murugan Idli Shop',
            category: 'Restaurant',
            prefix: 'R',
            lastIssuedNumber: 4,
            nowServingNumber: 2,
            waitingCount: 2,
            avgServiceMinutes: 4,
            queueStatus: 'open',
            kitchenStatus: 'preparing',
            lastUpdated: now,
          ),
        ];
        final tokens = [
          QueueTokenModel(
            tokenId: 'tok_3',
            userId: 'u_1',
            placeId: 'sample_restaurant_murugan',
            rawPlaceId: 'sample_restaurant_murugan',
            placeName: 'Murugan Idli Shop',
            category: 'Restaurant',
            queueType: 'Pre-Order',
            tokenNumber: 'R-3',
            positionNumber: 3,
            status: 'waiting',
            estimatedWaitMinutes: 4,
            isEmergency: false,
            patientName: 'Ananya',
            kitchenStatus: 'preparing',
            createdAt: now,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: StaffQueueConsoleScreen(
              staffOverrideStream: Stream.value(true),
              queuesOverrideStream: Stream.value(queues),
              tokensOverrideBuilder: (_) => Stream.value(tokens),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Murugan Idli Shop'), findsWidgets);
        expect(find.text('R-2'), findsOneWidget);
        expect(find.text('Call Next'), findsOneWidget);
        expect(find.text('Kitchen Progression'), findsOneWidget);
        expect(find.text('Complete'), findsOneWidget);
        expect(find.text('Skip'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);

        // Verify tapping Skip opens mandatory reason confirmation dialog.
        await tester.ensureVisible(find.text('Skip'));
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
        expect(find.text('Skip Token R-3'), findsOneWidget);
        expect(find.text('Skip Token'), findsOneWidget);
      },
    );
  });
}
