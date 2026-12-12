import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/appointment_model.dart';
import '../services/auth_service.dart';
import 'booking_repository.dart' show BookingException, BookingRepository;
import 'queue_repository.dart';

class AppointmentRepository {
  final FirebaseFirestore? _injectedFirestore;
  final AuthService _authService;

  AppointmentRepository({
    FirebaseFirestore? firestore,
    AuthService? authService,
  }) : _injectedFirestore = firestore,
       _authService = authService ?? AuthService();

  bool get _isReady => Firebase.apps.isNotEmpty || _injectedFirestore != null;

  FirebaseFirestore get _firestore =>
      _injectedFirestore ?? FirebaseFirestore.instance;

  /// Validates patient details and checks that appointment date/slot are valid & upcoming.
  static void validateAppointmentInput({
    required String placeId,
    required String patientName,
    required String phone,
    required DateTime appointmentDate,
    required String appointmentTime,
    DateTime? now,
  }) {
    if (patientName.trim().length < 2) {
      throw const BookingException(
        'Please enter a valid patient name (at least 2 characters).',
      );
    }
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7) {
      throw const BookingException('Please enter a valid phone number.');
    }
    BookingRepository.validateBookingSlot(
      placeId: placeId,
      bookingDate: appointmentDate,
      timeSlot: appointmentTime,
      now: now,
    );
  }

  /// Checks whether [existing] already has a confirmed appointment for the same place/date/slot.
  static bool hasDuplicateAppointmentSlot({
    required Iterable<AppointmentModel> existing,
    required String placeId,
    required DateTime appointmentDate,
    required String appointmentTime,
  }) {
    final safePlaceId = QueueRepository.docIdFor(placeId);
    final normalizedSlot = appointmentTime.trim().toLowerCase();
    return existing.any((a) {
      if (a.bookingStatus.toLowerCase() == 'cancelled') return false;
      if (a.placeId != safePlaceId) return false;
      final sameDay =
          a.appointmentDate.year == appointmentDate.year &&
          a.appointmentDate.month == appointmentDate.month &&
          a.appointmentDate.day == appointmentDate.day;
      return sameDay &&
          a.appointmentTime.trim().toLowerCase() == normalizedSlot;
    });
  }

  /// Atomically increments `queues/{placeId}` and writes `appointments/{id}` + `tokens/{id}`.
  Future<AppointmentModel> createAppointment({
    required String placeId,
    required String placeName,
    required String placeAddress,
    required String category,
    required String patientName,
    required String phone,
    required DateTime appointmentDate,
    required String appointmentTime,
    String? serviceType,
  }) async {
    if (!_isReady) {
      throw const BookingException('Firebase is not initialized.');
    }
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) {
      throw const BookingException('Please sign in to book an appointment.');
    }

    validateAppointmentInput(
      placeId: placeId,
      patientName: patientName,
      phone: phone,
      appointmentDate: appointmentDate,
      appointmentTime: appointmentTime,
    );

    final safePlaceId = QueueRepository.docIdFor(placeId);
    try {
      final existingSnap = await _firestore
          .collection('appointments')
          .where('userId', isEqualTo: uid)
          .get();
      final existing = existingSnap.docs.map(
        (d) => AppointmentModel.fromJson(d.data(), d.id),
      );
      if (hasDuplicateAppointmentSlot(
        existing: existing,
        placeId: safePlaceId,
        appointmentDate: appointmentDate,
        appointmentTime: appointmentTime,
      )) {
        throw const BookingException(
          'You already have a confirmed appointment for this date and time slot.',
        );
      }
    } on BookingException {
      rethrow;
    } catch (e, st) {
      debugPrint('AppointmentRepository duplicate check failed: $e\n$st');
      throw BookingException(BookingRepository.friendlyErrorMessage(e));
    }
    final queueRef = _firestore.collection('queues').doc(safePlaceId);
    final appointmentRef = _firestore.collection('appointments').doc();
    final tokenRef = _firestore.collection('tokens').doc();
    final trimmedCategory = category.trim();
    final prefix = trimmedCategory.isNotEmpty
        ? trimmedCategory.substring(0, 1).toUpperCase()
        : 'A';

    AppointmentModel? createdAppointment;
    Object? innerError;
    StackTrace? innerStack;

    try {
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final queueSnap = await transaction.get(queueRef);

          late final int newIssued;
          late final int nowServing;
          late final int newWaiting;
          late final int avgMinutes;

          if (!queueSnap.exists) {
            newIssued = 1;
            nowServing = 0;
            newWaiting = 1;
            avgMinutes = 10;
            transaction.set(queueRef, {
              'placeId': safePlaceId,
              'rawPlaceId': placeId,
              'placeName': placeName,
              'category': category,
              'prefix': prefix,
              'lastIssuedNumber': newIssued,
              'nowServingNumber': nowServing,
              'waitingCount': newWaiting,
              'avgServiceMinutes': avgMinutes,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          } else {
            final data = queueSnap.data() ?? <String, dynamic>{};
            final prevIssued = (data['lastIssuedNumber'] as num?)?.toInt() ?? 0;
            final prevWaiting = (data['waitingCount'] as num?)?.toInt() ?? 0;
            nowServing = (data['nowServingNumber'] as num?)?.toInt() ?? 0;
            avgMinutes = (data['avgServiceMinutes'] as num?)?.toInt() ?? 10;
            newIssued = prevIssued + 1;
            newWaiting = prevWaiting + 1;
            transaction.update(queueRef, {
              'lastIssuedNumber': newIssued,
              'waitingCount': newWaiting,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }

          final tokenNumber = '$prefix-${100 + newIssued}';
          final appointment = AppointmentModel(
            appointmentId: appointmentRef.id,
            userId: uid,
            placeId: safePlaceId,
            placeName: placeName,
            placeAddress: placeAddress,
            category: category,
            patientName: patientName.trim(),
            phone: phone.trim(),
            appointmentDate: appointmentDate,
            appointmentTime: appointmentTime,
            tokenNumber: tokenNumber,
            bookingStatus: 'confirmed',
            createdAt: DateTime.now(),
          );

          final apptPayload = appointment.toJson();
          if (serviceType != null && serviceType.trim().isNotEmpty) {
            apptPayload['serviceType'] = serviceType.trim();
          }
          transaction.set(appointmentRef, apptPayload);
          transaction.set(tokenRef, {
            'userId': uid,
            'placeId': safePlaceId,
            'rawPlaceId': placeId,
            'placeName': placeName,
            'category': category,
            'queueType': (serviceType != null && serviceType.trim().isNotEmpty)
                ? '${serviceType.trim()} • $appointmentTime'
                : 'Appointment • $appointmentTime',
            'tokenNumber': tokenNumber,
            'positionNumber': newIssued,
            'status': 'waiting',
            'estimatedWaitMinutes':
                (newIssued - nowServing).clamp(1, 100000) * avgMinutes,
            'isEmergency': false,
            'patientName': patientName.trim(),
            'createdAt': FieldValue.serverTimestamp(),
          });

          createdAppointment = appointment;
        } catch (e, st) {
          innerError = e;
          innerStack = st;
          debugPrint(
            'AppointmentRepository.createAppointment transaction error: $e\n$st',
          );
          rethrow;
        }
      });
    } catch (e, st) {
      final rootError = innerError ?? e;
      final rootStack = innerStack ?? st;
      debugPrint(
        'AppointmentRepository.createAppointment failed: $rootError (outer: $e)\n$rootStack',
      );
      throw BookingException(BookingRepository.friendlyErrorMessage(rootError));
    }

    if (createdAppointment == null) {
      throw const BookingException('Appointment could not be finalized.');
    }
    return createdAppointment!;
  }

  Future<void> cancelAppointment(String appointmentId) async {
    if (!_isReady) {
      throw const BookingException('Firebase is not initialized.');
    }
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) {
      throw const BookingException('Please sign in to cancel an appointment.');
    }

    final apptRef = _firestore.collection('appointments').doc(appointmentId);
    final apptPreview = await apptRef.get();
    if (!apptPreview.exists || apptPreview.data() == null) {
      throw const BookingException('Appointment not found.');
    }
    final previewData = apptPreview.data()!;
    if (previewData['userId'] != uid) {
      throw const BookingException(
        'Unauthorized: you can only cancel your own appointments.',
      );
    }

    final safePlaceId = (previewData['placeId'] as String?) ?? '';
    final tokenNum = (previewData['tokenNumber'] as String?) ?? '';
    String? matchingTokenId;
    if (safePlaceId.isNotEmpty && tokenNum.isNotEmpty) {
      final tokenSnap = await _firestore
          .collection('tokens')
          .where('userId', isEqualTo: uid)
          .get();
      for (final d in tokenSnap.docs) {
        final t = d.data();
        if (t['placeId'] == safePlaceId &&
            t['tokenNumber'] == tokenNum &&
            QueueRepository.isTokenActive((t['status'] as String?) ?? '')) {
          matchingTokenId = d.id;
          break;
        }
      }
    }

    Object? innerError;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final apptSnap = await transaction.get(apptRef);
          if (!apptSnap.exists || apptSnap.data() == null) {
            throw const BookingException('Appointment not found.');
          }
          final aData = apptSnap.data()!;
          if (aData['userId'] != uid) {
            throw const BookingException('Unauthorized cancellation request.');
          }
          if (aData['bookingStatus'] == 'cancelled') {
            throw const BookingException('Appointment is already cancelled.');
          }

          final tokenRef = matchingTokenId != null
              ? _firestore.collection('tokens').doc(matchingTokenId)
              : null;
          final queueRef = safePlaceId.isNotEmpty
              ? _firestore.collection('queues').doc(safePlaceId)
              : null;
          final lockRef = queueRef?.collection('active_users').doc(uid);

          final tokenSnap = tokenRef != null
              ? await transaction.get(tokenRef)
              : null;
          final queueSnap = queueRef != null
              ? await transaction.get(queueRef)
              : null;
          final lockSnap = lockRef != null
              ? await transaction.get(lockRef)
              : null;

          transaction.update(apptRef, {
            'bookingStatus': 'cancelled',
            'updatedAt': FieldValue.serverTimestamp(),
          });

          bool tokenCancelled = false;
          if (tokenRef != null &&
              tokenSnap != null &&
              tokenSnap.exists &&
              tokenSnap.data() != null &&
              QueueRepository.isTokenActive(
                (tokenSnap.data()!['status'] as String?) ?? '',
              )) {
            transaction.update(tokenRef, {
              'status': 'cancelled',
              'cancelReason': 'Appointment cancelled by user',
              'updatedAt': FieldValue.serverTimestamp(),
            });
            tokenCancelled = true;
          }

          if (tokenCancelled &&
              queueRef != null &&
              queueSnap != null &&
              queueSnap.exists &&
              queueSnap.data() != null) {
            final prevWaiting =
                (queueSnap.data()!['waitingCount'] as num?)?.toInt() ?? 0;
            if (prevWaiting >= 1) {
              transaction.update(queueRef, {
                'waitingCount': QueueRepository.decrementedWaitingCount(
                  prevWaiting,
                ),
                'lastCancelledTokenId': matchingTokenId,
                'updatedAt': FieldValue.serverTimestamp(),
              });
            }
          }

          if (lockRef != null &&
              lockSnap != null &&
              lockSnap.exists &&
              lockSnap.data()?['tokenId'] == matchingTokenId) {
            transaction.delete(lockRef);
          }
        } catch (e) {
          innerError = e;
          rethrow;
        }
      });
    } catch (e) {
      throw BookingException(
        BookingRepository.friendlyErrorMessage(innerError ?? e),
      );
    }
  }

  Stream<List<AppointmentModel>> watchMyAppointments() {
    if (!_isReady) return Stream.value(const []);
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) return Stream.value(const []);

    return _firestore
        .collection('appointments')
        .where('userId', isEqualTo: uid)
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map((d) => AppointmentModel.fromJson(d.data(), d.id))
              .toList();
          list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return list;
        });
  }
}
