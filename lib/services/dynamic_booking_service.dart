import '../models/appointment_model.dart';
import '../models/queue_status_model.dart';
import '../repositories/appointment_repository.dart';
import '../repositories/queue_repository.dart';

class DynamicBookingService {
  final AppointmentRepository _appointmentRepo;
  final QueueRepository _queueRepo;

  DynamicBookingService({
    AppointmentRepository? appointmentRepository,
    QueueRepository? queueRepository,
  })  : _appointmentRepo = appointmentRepository ?? AppointmentRepository(),
        _queueRepo = queueRepository ?? QueueRepository();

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
    String? serviceType,
  }) {
    return _appointmentRepo.createAppointment(
      placeId: placeId,
      placeName: placeName,
      placeAddress: placeAddress,
      category: category,
      patientName: patientName,
      phone: phone,
      appointmentDate: appointmentDate,
      appointmentTime: appointmentTime,
      serviceType: serviceType,
    );
  }

  Stream<QueueStatusModel?> streamQueueStatus(String placeId) {
    return _queueRepo.watchQueue(placeId).map((queue) {
      if (queue == null) return null;
      return QueueStatusModel(
        placeId: queue.placeId,
        currentToken: queue.nowServingToken,
        waitingCount: queue.waitingCount,
        estimatedWaitingTime: queue.estimatedWaitingMinutes,
        lastUpdated: queue.lastUpdated,
      );
    });
  }
}
