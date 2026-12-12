import 'package:cloud_firestore/cloud_firestore.dart';

class HospitalTokenModel {
  final String tokenId;
  final String userId;
  final String hospitalId;
  final String patientName;
  final String department;
  final String tokenNumber;
  final String
  queueStatus; // e.g., "waiting", "active", "completed", "cancelled"
  final int estimatedTime;
  final String qrCode;
  final DateTime createdAt;

  HospitalTokenModel({
    required this.tokenId,
    required this.userId,
    required this.hospitalId,
    required this.patientName,
    required this.department,
    required this.tokenNumber,
    required this.queueStatus,
    required this.estimatedTime,
    required this.qrCode,
    required this.createdAt,
  });

  factory HospitalTokenModel.fromJson(
    Map<String, dynamic> json,
    String documentId,
  ) {
    return HospitalTokenModel(
      tokenId: documentId,
      userId: json['userId'] ?? '',
      hospitalId: json['hospitalId'] ?? '',
      patientName: json['patientName'] ?? '',
      department: json['department'] ?? '',
      tokenNumber: json['tokenNumber'] ?? '',
      queueStatus: json['queueStatus'] ?? 'waiting',
      estimatedTime: json['estimatedTime'] ?? 0,
      qrCode: json['qrCode'] ?? '',
      createdAt: (json['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'hospitalId': hospitalId,
      'patientName': patientName,
      'department': department,
      'tokenNumber': tokenNumber,
      'queueStatus': queueStatus,
      'estimatedTime': estimatedTime,
      'qrCode': qrCode,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
