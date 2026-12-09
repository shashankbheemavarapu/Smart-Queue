import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/hospital_model.dart';
import '../models/hospital_queue_model.dart';
import '../models/hospital_token_model.dart';

class HospitalRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<HospitalModel?> getHospital(String hospitalId) {
    return _firestore.collection('hospitals').doc(hospitalId).snapshots().map((doc) {
      if (doc.exists) {
        return HospitalModel.fromJson(doc.data()!, doc.id);
      }
      return null;
    });
  }

  Stream<HospitalQueueModel?> streamHospitalQueueUpdates(String hospitalId) {
    return _firestore
        .collection('hospital_queues')
        .where('hospitalId', isEqualTo: hospitalId)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isNotEmpty) {
        return HospitalQueueModel.fromJson(snapshot.docs.first.data(), snapshot.docs.first.id);
      }
      return null;
    });
  }

  Future<HospitalTokenModel> generateHospitalToken({
    required String userId,
    required String hospitalId,
    required String patientName,
    required String department,
  }) async {
    // In a real app, this should be a Firestore Transaction to ensure atomic token numbering
    final tokenRef = _firestore.collection('hospital_tokens').doc();
    final qrCodeData = 'hospital_${hospitalId}_token_${tokenRef.id}';
    
    final token = HospitalTokenModel(
      tokenId: tokenRef.id,
      userId: userId,
      hospitalId: hospitalId,
      patientName: patientName,
      department: department,
      tokenNumber: 'H-${DateTime.now().millisecondsSinceEpoch % 1000}', // Mock logic
      queueStatus: 'waiting',
      estimatedTime: 45, // Mock data
      qrCode: qrCodeData,
      createdAt: DateTime.now(),
    );

    await tokenRef.set(token.toJson());
    return token;
  }

  Future<void> cancelHospitalToken(String tokenId) async {
    await _firestore.collection('hospital_tokens').doc(tokenId).update({
      'queueStatus': 'cancelled',
    });
  }

  Stream<List<HospitalTokenModel>> getUserHospitalTokens(String userId) {
    return _firestore
        .collection('hospital_tokens')
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => HospitalTokenModel.fromJson(doc.data(), doc.id))
          .toList();
    });
  }
}
