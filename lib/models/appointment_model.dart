import 'package:cloud_firestore/cloud_firestore.dart';

class AppointmentModel {
  final String appointmentId;
  final String userId;
  final String placeId;
  final String placeName;
  final String placeAddress;
  final String category;
  final String patientName;
  final String phone;
  final DateTime appointmentDate;
  final String appointmentTime;
  final String tokenNumber;
  final String bookingStatus;
  final DateTime createdAt;

  AppointmentModel({
    required this.appointmentId,
    required this.userId,
    required this.placeId,
    required this.placeName,
    required this.placeAddress,
    required this.category,
    required this.patientName,
    required this.phone,
    required this.appointmentDate,
    required this.appointmentTime,
    required this.tokenNumber,
    required this.bookingStatus,
    required this.createdAt,
  });

  factory AppointmentModel.fromJson(Map<String, dynamic> json, String id) {
    return AppointmentModel(
      appointmentId: id,
      userId: json['userId'] ?? '',
      placeId: json['placeId'] ?? '',
      placeName: json['placeName'] ?? '',
      placeAddress: json['placeAddress'] ?? '',
      category: json['category'] ?? '',
      patientName: json['patientName'] ?? '',
      phone: json['phone'] ?? '',
      appointmentDate:
          (json['appointmentDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      appointmentTime: json['appointmentTime'] ?? '',
      tokenNumber: json['tokenNumber'] ?? '',
      bookingStatus: json['bookingStatus'] ?? 'pending',
      createdAt: (json['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'placeId': placeId,
      'placeName': placeName,
      'placeAddress': placeAddress,
      'category': category,
      'patientName': patientName,
      'phone': phone,
      'appointmentDate': Timestamp.fromDate(appointmentDate),
      'appointmentTime': appointmentTime,
      'tokenNumber': tokenNumber,
      'bookingStatus': bookingStatus,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
