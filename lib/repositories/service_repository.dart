import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/service_model.dart';

class ServiceRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String _getCollectionName(String category) {
    switch (category.toLowerCase()) {
      case 'hospitals': return 'hospitals';
      case 'temples': return 'temples';
      case 'government offices': return 'government_offices';
      case 'restaurants': return 'restaurants';
      case 'college offices': return 'college_offices';
      case 'bus pass centers': return 'bus_pass_centers';
      default: return 'services';
    }
  }

  // Fetch Nearby Services using a naive city/radius approach
  // In a real app with geofirestore, this would use a geo-query
  Stream<List<ServiceModel>> getNearbyServices(String category, String city) {
    return _firestore
        .collection(_getCollectionName(category))
        .where('city', isEqualTo: city)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ServiceModel.fromJson(doc.data(), doc.id))
          .toList();
    });
  }

  Stream<List<ServiceModel>> getTrendingServices(String category) {
    return _firestore
        .collection(_getCollectionName(category))
        .orderBy('liveQueueCount', descending: true)
        .limit(10)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ServiceModel.fromJson(doc.data(), doc.id))
          .toList();
    });
  }

  Stream<List<ServiceModel>> getRecommendedServices(String category) {
    return _firestore
        .collection(_getCollectionName(category))
        .where('aiRecommended', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ServiceModel.fromJson(doc.data(), doc.id))
          .toList();
    });
  }
}
