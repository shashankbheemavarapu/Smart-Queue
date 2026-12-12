import '../repositories/appointment_repository.dart';
import '../repositories/queue_repository.dart';

class AppointmentService {
  final AppointmentRepository _appointmentRepo;
  final QueueRepository _queueRepo;

  AppointmentService({
    AppointmentRepository? appointmentRepository,
    QueueRepository? queueRepository,
  }) : _appointmentRepo = appointmentRepository ?? AppointmentRepository(),
       _queueRepo = queueRepository ?? QueueRepository();

  Future<String> bookAppointment({
    required String placeId,
    required String placeName,
    required String placeAddress,
    required DateTime appointmentDate,
    required String appointmentTime,
    required String patientName,
    required String phone,
    String category = 'Hospital',
    int? doctorId,
  }) async {
    final appointment = await _appointmentRepo.createAppointment(
      placeId: placeId,
      placeName: placeName,
      placeAddress: placeAddress,
      category: category,
      patientName: patientName,
      phone: phone,
      appointmentDate: appointmentDate,
      appointmentTime: appointmentTime,
    );
    return appointment.appointmentId;
  }

  Future<Map<String, dynamic>> bookQueueToken(
    String placeId, {
    String? placeName,
    String category = 'Hospital',
    String queueType = 'General Consultation',
    String? patientName,
    bool isEmergency = false,
  }) async {
    final token = await _queueRepo.joinQueue(
      placeId,
      placeName: placeName,
      category: category,
      queueType: queueType,
      patientName: patientName,
      isEmergency: isEmergency,
    );
    return {
      'token_id': token.tokenId,
      'token_number': token.positionNumber,
      'token_code': token.tokenNumber,
      'waiting': token.positionNumber,
      'estimated_wait': token.estimatedWaitMinutes,
    };
  }

  Stream<Map<String, dynamic>> streamQueueStatus(String placeId) {
    return _queueRepo.watchQueue(placeId).map((queue) {
      if (queue == null) {
        return <String, dynamic>{
          'current_token': 0,
          'waiting_count': 0,
          'estimated_wait': 10,
          'now_serving_token': 'A-0',
        };
      }
      return <String, dynamic>{
        'current_token': queue.nowServingNumber,
        'last_issued': queue.lastIssuedNumber,
        'waiting_count': queue.waitingCount,
        'estimated_wait': queue.estimatedWaitingMinutes,
        'now_serving_token': queue.nowServingToken,
      };
    });
  }

  Future<List<Map<String, dynamic>>> getAppointments() async {
    final list = await _appointmentRepo.watchMyAppointments().first;
    return list
        .map(
          (a) => {
            'id': a.appointmentId,
            'placeId': a.placeId,
            'placeName': a.placeName,
            'hospital_name': a.placeName,
            'appointment_date': a.appointmentDate.toIso8601String(),
            'appointment_time': a.appointmentTime,
            'token_number': a.tokenNumber,
            'status': a.bookingStatus,
          },
        )
        .toList();
  }
}
