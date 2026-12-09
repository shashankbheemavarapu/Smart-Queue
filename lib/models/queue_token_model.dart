import 'package:cloud_firestore/cloud_firestore.dart';

/// Represents a live queue state stored at `queues/{placeId}` in Firestore.
class QueueDocumentModel {
  final String placeId;
  final String rawPlaceId;
  final String placeName;
  final String category;
  final String prefix;
  final int lastIssuedNumber;
  final int nowServingNumber;
  final int waitingCount;
  final int avgServiceMinutes;
  final DateTime lastUpdated;

  const QueueDocumentModel({
    required this.placeId,
    required this.rawPlaceId,
    required this.placeName,
    required this.category,
    required this.prefix,
    required this.lastIssuedNumber,
    required this.nowServingNumber,
    required this.waitingCount,
    required this.avgServiceMinutes,
    required this.lastUpdated,
  });

  String get nowServingToken => '$prefix-$nowServingNumber';

  int get estimatedWaitingMinutes => waitingCount * avgServiceMinutes;

  factory QueueDocumentModel.fromFirestore(
    Map<String, dynamic> data,
    String docId,
  ) {
    final issued = (data['lastIssuedNumber'] as num?)?.toInt() ?? 0;
    final serving = (data['nowServingNumber'] as num?)?.toInt() ?? 0;
    final rawWaiting = (data['waitingCount'] as num?)?.toInt();
    final computedWaiting =
        rawWaiting ?? (issued - serving).clamp(0, 1000000);
    return QueueDocumentModel(
      placeId: docId,
      rawPlaceId: (data['rawPlaceId'] as String?) ?? docId,
      placeName: (data['placeName'] as String?) ?? 'Service Center',
      category: (data['category'] as String?) ?? 'Service',
      prefix: (data['prefix'] as String?) ?? 'Q',
      lastIssuedNumber: issued,
      nowServingNumber: serving,
      waitingCount: computedWaiting,
      avgServiceMinutes: (data['avgServiceMinutes'] as num?)?.toInt() ?? 5,
      lastUpdated:
          (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

/// Represents an individual user's queue token stored at `tokens/{tokenId}`.
class QueueTokenModel {
  final String tokenId;
  final String userId;
  final String placeId;
  final String rawPlaceId;
  final String placeName;
  final String category;
  final String queueType;
  final String tokenNumber;
  final int positionNumber;
  final String status; // waiting | serving | completed | cancelled
  final int estimatedWaitMinutes;
  final bool isEmergency;
  final String patientName;
  final DateTime createdAt;

  const QueueTokenModel({
    required this.tokenId,
    required this.userId,
    required this.placeId,
    required this.rawPlaceId,
    required this.placeName,
    required this.category,
    required this.queueType,
    required this.tokenNumber,
    required this.positionNumber,
    required this.status,
    required this.estimatedWaitMinutes,
    required this.isEmergency,
    required this.patientName,
    required this.createdAt,
  });

  factory QueueTokenModel.fromFirestore(
    Map<String, dynamic> data,
    String id,
  ) {
    return QueueTokenModel(
      tokenId: id,
      userId: (data['userId'] as String?) ?? '',
      placeId: (data['placeId'] as String?) ?? '',
      rawPlaceId: (data['rawPlaceId'] as String?) ?? (data['placeId'] as String? ?? ''),
      placeName: (data['placeName'] as String?) ?? 'Service Queue',
      category: (data['category'] as String?) ?? 'Service',
      queueType: (data['queueType'] as String?) ?? 'General',
      tokenNumber: (data['tokenNumber'] as String?) ?? 'Q-1',
      positionNumber: (data['positionNumber'] as num?)?.toInt() ?? 1,
      status: (data['status'] as String?) ?? 'waiting',
      estimatedWaitMinutes:
          (data['estimatedWaitMinutes'] as num?)?.toInt() ?? 10,
      isEmergency: (data['isEmergency'] as bool?) ?? false,
      patientName: (data['patientName'] as String?) ?? 'Guest',
      createdAt:
          (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      'placeId': placeId,
      'rawPlaceId': rawPlaceId,
      'placeName': placeName,
      'category': category,
      'queueType': queueType,
      'tokenNumber': tokenNumber,
      'positionNumber': positionNumber,
      'status': status,
      'estimatedWaitMinutes': estimatedWaitMinutes,
      'isEmergency': isEmergency,
      'patientName': patientName,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
