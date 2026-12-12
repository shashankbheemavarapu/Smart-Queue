import 'package:cloud_firestore/cloud_firestore.dart';

class QueueStatusModel {
  final String placeId;
  final String currentToken;
  final int waitingCount;
  final int estimatedWaitingTime; // in minutes
  final DateTime lastUpdated;

  QueueStatusModel({
    required this.placeId,
    required this.currentToken,
    required this.waitingCount,
    required this.estimatedWaitingTime,
    required this.lastUpdated,
  });

  factory QueueStatusModel.fromJson(Map<String, dynamic> json, String id) {
    return QueueStatusModel(
      placeId: id,
      currentToken: json['currentToken'] ?? '000',
      waitingCount: json['waitingCount'] ?? 0,
      estimatedWaitingTime: json['estimatedWaitingTime'] ?? 0,
      lastUpdated:
          (json['lastUpdated'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'currentToken': currentToken,
      'waitingCount': waitingCount,
      'estimatedWaitingTime': estimatedWaitingTime,
      'lastUpdated': FieldValue.serverTimestamp(),
    };
  }
}
