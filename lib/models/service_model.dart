import 'package:cloud_firestore/cloud_firestore.dart';

class ServiceModel {
  final String id;
  final String name;
  final String address;
  final String city;
  final double latitude;
  final double longitude;
  final String imageUrl;
  final String crowdLevel;
  final int waitingTime;
  final int liveQueueCount;
  final bool openStatus;
  final bool aiRecommended;
  final DateTime createdAt;

  ServiceModel({
    required this.id,
    required this.name,
    required this.address,
    required this.city,
    required this.latitude,
    required this.longitude,
    required this.imageUrl,
    required this.crowdLevel,
    required this.waitingTime,
    required this.liveQueueCount,
    required this.openStatus,
    required this.aiRecommended,
    required this.createdAt,
  });

  factory ServiceModel.fromJson(Map<String, dynamic> json, String documentId) {
    return ServiceModel(
      id: documentId,
      name: json['name'] ?? '',
      address: json['address'] ?? '',
      city: json['city'] ?? '',
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      imageUrl: json['imageUrl'] ?? '',
      crowdLevel: json['crowdLevel'] ?? 'Low',
      waitingTime: json['waitingTime'] ?? 0,
      liveQueueCount: json['liveQueueCount'] ?? 0,
      openStatus: json['openStatus'] ?? false,
      aiRecommended: json['aiRecommended'] ?? false,
      createdAt: (json['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'address': address,
      'city': city,
      'latitude': latitude,
      'longitude': longitude,
      'imageUrl': imageUrl,
      'crowdLevel': crowdLevel,
      'waitingTime': waitingTime,
      'liveQueueCount': liveQueueCount,
      'openStatus': openStatus,
      'aiRecommended': aiRecommended,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
