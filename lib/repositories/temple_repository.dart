import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/temple_token_model.dart';
class TempleRepository {
  final _firestore = FirebaseFirestore.instance;
  Future<TempleTokenModel> joinQueue({required String userId, required String templeId, required String queueType}) async {
    final ref = _firestore.collection('temple_tokens').doc();
    final t = TempleTokenModel(tokenId: ref.id, userId: userId, templeId: templeId, queueType: queueType, tokenNumber: 'T-100', qrCode: 'qr', status: 'waiting', darshanTime: DateTime.now());
    await ref.set({'userId': userId, 'templeId': templeId, 'queueType': queueType, 'status': 'waiting'});
    return t;
  }
}
