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
  })  : _injectedFirestore = firestore,
        _authService = authService ?? AuthService();

  bool get _isReady => Firebase.apps.isNotEmpty || _injectedFirestore != null;

  FirebaseFirestore get _firestore =>
      _injectedFirestore ?? FirebaseFirestore.instance;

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
  }) async {
    if (!_isReady) {
      throw Exception('Firebase is not initialized.');
    }
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) {
      throw Exception('Please sign in to book an appointment.');
    }

    final safePlaceId = QueueRepository.docIdFor(placeId);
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
            final prevIssued =
                (data['lastIssuedNumber'] as num?)?.toInt() ?? 0;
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

          transaction.set(appointmentRef, appointment.toJson());
          transaction.set(tokenRef, {
            'userId': uid,
            'placeId': safePlaceId,
            'rawPlaceId': placeId,
            'placeName': placeName,
            'category': category,
            'queueType': 'Appointment • $appointmentTime',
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
    if (!_isReady) throw Exception('Firebase is not initialized.');
    await _firestore.collection('appointments').doc(appointmentId).update({
      'bookingStatus': 'cancelled',
      'updatedAt': FieldValue.serverTimestamp(),
    });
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
