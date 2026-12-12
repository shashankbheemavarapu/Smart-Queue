import 'package:cloud_firestore/cloud_firestore.dart';

class HospitalQueueModel {
  final String queueId;
  final String hospitalId;
  final String currentToken;
  final int totalWaiting;
  final int estimatedTime;
  final DateTime updatedAt;

  HospitalQueueModel({
    required this.queueId,
    required this.hospitalId,
    required this.currentToken,
    required this.totalWaiting,
    required this.estimatedTime,
    required this.updatedAt,
  });

  factory HospitalQueueModel.fromJson(
    Map<String, dynamic> json,
    String documentId,
  ) {
    return HospitalQueueModel(
      queueId: documentId,
      hospitalId: json['hospitalId'] ?? '',
      currentToken: json['currentToken'] ?? '',
      totalWaiting: json['totalWaiting'] ?? 0,
      estimatedTime: json['estimatedTime'] ?? 0,
      updatedAt: (json['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'hospitalId': hospitalId,
      'currentToken': currentToken,
      'totalWaiting': totalWaiting,
      'estimatedTime': estimatedTime,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
