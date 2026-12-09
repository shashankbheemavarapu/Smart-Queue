import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/appointment_model.dart';
import '../models/queue_status_model.dart';

class DynamicBookingService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<AppointmentModel> bookAppointment({
    required String userId,
    required String placeId,
    required String placeName,
    required String placeAddress,
    required String category,
    required String patientName,
    required String phone,
    required DateTime appointmentDate,
    required String appointmentTime,
  }) async {
    // 1. Check if the Queue document exists for this Google Place ID
    final queueRef = _firestore.collection('service_queue').doc(placeId);
    
    // We run a transaction to safely increment the queue counter
    return await _firestore.runTransaction((transaction) async {
      final queueSnapshot = await transaction.get(queueRef);

      int currentWaitingCount = 0;

      if (!queueSnapshot.exists) {
        // Lazy-create the queue document for this physical place!
        final newQueue = QueueStatusModel(
          placeId: placeId,
          currentToken: '000',
          waitingCount: 1,
          estimatedWaitingTime: 15, // 15 mins base estimate
          lastUpdated: DateTime.now(),
        );
        transaction.set(queueRef, newQueue.toJson());
        currentWaitingCount = 1;
      } else {
        // Queue exists, increment it
        currentWaitingCount = (queueSnapshot.data()?['waitingCount'] ?? 0) + 1;
        transaction.update(queueRef, {
          'waitingCount': currentWaitingCount,
          'estimatedWaitingTime': currentWaitingCount * 15, // 15 mins per person
          'lastUpdated': FieldValue.serverTimestamp(),
        });
      }

      // Generate a dynamic token number
      final tokenNum = '${category.substring(0, 1).toUpperCase()}-${100 + currentWaitingCount}';

      // 2. Create the Appointment Document
      final appointmentRef = _firestore.collection('appointments').doc();
      final appointment = AppointmentModel(
        appointmentId: appointmentRef.id,
        userId: userId,
        placeId: placeId,
        placeName: placeName,
        placeAddress: placeAddress,
        category: category,
        patientName: patientName,
        phone: phone,
        appointmentDate: appointmentDate,
        appointmentTime: appointmentTime,
        tokenNumber: tokenNum,
        bookingStatus: 'confirmed',
        createdAt: DateTime.now(),
      );

      transaction.set(appointmentRef, appointment.toJson());

      return appointment;
    });
  }

  // Stream real-time updates for a specific Google Place Queue
  Stream<QueueStatusModel?> streamQueueStatus(String placeId) {
    return _firestore.collection('service_queue').doc(placeId).snapshots().map((doc) {
      if (doc.exists) {
        return QueueStatusModel.fromJson(doc.data()!, doc.id);
      }
      return null; // No one has booked here yet
    });
  }
}
