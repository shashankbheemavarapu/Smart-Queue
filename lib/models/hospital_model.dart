
class HospitalModel {
  final String hospitalId;
  final String name;
  final String city;
  final String address;
  final String imageUrl;
  final List<String> departments;
  final bool emergencyAvailable;
  final String crowdLevel;
  final int averageWaitingTime;

  HospitalModel({
    required this.hospitalId,
    required this.name,
    required this.city,
    required this.address,
    required this.imageUrl,
    required this.departments,
    required this.emergencyAvailable,
    required this.crowdLevel,
    required this.averageWaitingTime,
  });

  factory HospitalModel.fromJson(Map<String, dynamic> json, String documentId) {
    return HospitalModel(
      hospitalId: documentId,
      name: json['name'] ?? '',
      city: json['city'] ?? '',
      address: json['address'] ?? '',
      imageUrl: json['imageUrl'] ?? '',
      departments: List<String>.from(json['departments'] ?? []),
      emergencyAvailable: json['emergencyAvailable'] ?? false,
      crowdLevel: json['crowdLevel'] ?? 'Low',
      averageWaitingTime: json['averageWaitingTime'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'city': city,
      'address': address,
      'imageUrl': imageUrl,
      'departments': departments,
      'emergencyAvailable': emergencyAvailable,
      'crowdLevel': crowdLevel,
      'averageWaitingTime': averageWaitingTime,
    };
  }
}
