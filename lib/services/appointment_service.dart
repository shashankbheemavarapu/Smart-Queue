import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';

class AppointmentService {
  Future<String> bookAppointment({
    required String placeId,
    required String placeName,
    required String placeAddress,
    required DateTime appointmentDate,
    required String appointmentTime,
    required String patientName,
    required String phone,
    int? doctorId,
  }) async {
    final int hospitalId = int.tryParse(placeId) ?? 1;
    final int selectedDoctorId = doctorId ?? 1; // Default to 1 if not provided
    
    final url = Uri.parse('${ApiConfig.baseUrl}/appointments');
    
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'user_name': patientName,
          'hospital_id': hospitalId,
          'doctor_id': selectedDoctorId,
          'appointment_date': appointmentDate.toIso8601String().split('T').first,
          'appointment_time': appointmentTime,
        }),
      );
      
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json.decode(response.body);
        return data['id'].toString();
      } else {
        throw Exception('Failed to book appointment: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> bookQueueToken(String placeId) async {
    final int hospitalId = int.tryParse(placeId) ?? 1;
    final url = Uri.parse('${ApiConfig.baseUrl}/queue/$hospitalId/book');
    
    try {
      final response = await http.post(url);
      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('Failed to book queue token: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }

  Stream<Map<String, dynamic>> streamQueueStatus(String placeId) async* {
    final int hospitalId = int.tryParse(placeId) ?? 1;
    final url = Uri.parse('${ApiConfig.baseUrl}/queue/$hospitalId');
    
    while (true) {
      try {
        final response = await http.get(url);
        if (response.statusCode == 200) {
          yield json.decode(response.body);
        }
      } catch (e) {
        // yield empty or error state if needed
      }
      await Future.delayed(const Duration(seconds: 5)); // Polling fallback for stream
    }
  }

  Future<List<dynamic>> getAppointments(String userName) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/appointments?user_name=$userName');
    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      return [];
    } catch (e) {
      return [];
    }
  }
}
