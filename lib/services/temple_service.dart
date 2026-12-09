import '../models/temple_token_model.dart';
import '../models/temple_queue_model.dart';
import '../repositories/temple_repository.dart';

class TempleService {
  final _repo = TempleRepository();
  Future<TempleTokenModel> joinVipQueue(String uid, String tid) => _repo.joinQueue(userId: uid, templeId: tid, queueType: 'VIP');
  Future<TempleTokenModel> joinFreeQueue(String uid, String tid) => _repo.joinQueue(userId: uid, templeId: tid, queueType: 'FREE');

  Stream<TempleQueueModel?> streamTempleUpdates(String templeId, String queueType) {
    // Stub implementation for now
    return Stream.value(null);
  }
}
