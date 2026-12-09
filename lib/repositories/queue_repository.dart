import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/queue_token_model.dart';
import '../services/auth_service.dart';
import 'booking_repository.dart' show BookingException, BookingRepository;

class QueueRepository {
  final FirebaseFirestore? _injectedFirestore;
  final AuthService _authService;

  QueueRepository({
    FirebaseFirestore? firestore,
    AuthService? authService,
  })  : _injectedFirestore = firestore,
        _authService = authService ?? AuthService();

  bool get _isReady => Firebase.apps.isNotEmpty || _injectedFirestore != null;

  FirebaseFirestore get _firestore =>
      _injectedFirestore ?? FirebaseFirestore.instance;

  /// Converts arbitrary place IDs (e.g. `node/12345`) into valid Firestore doc IDs.
  static String docIdFor(String placeId) =>
      placeId.trim().replaceAll('/', '_');

  static String _prefixFor(String category, bool isEmergency) {
    if (isEmergency) return 'EMERGENCY-E';
    final trimmed = category.trim();
    if (trimmed.isEmpty) return 'Q';
    return trimmed.substring(0, 1).toUpperCase();
  }

  /// Atomically increments `queues/{placeId}` and issues a `tokens/{tokenId}` doc.
  Future<QueueTokenModel> joinQueue(
    String placeId, {
    String? placeName,
    String category = 'Hospital',
    String queueType = 'General Consultation',
    String? patientName,
    bool isEmergency = false,
  }) async {
    if (!_isReady) {
      throw Exception('Firebase is not initialized.');
    }
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) {
      throw Exception('Please sign in to join a queue.');
    }

    final safePlaceId = docIdFor(placeId);
    final queueRef = _firestore.collection('queues').doc(safePlaceId);
    final tokenRef = _firestore.collection('tokens').doc();
    final prefix = _prefixFor(category, isEmergency);

    QueueTokenModel? createdToken;
    Object? innerError;
    StackTrace? innerStack;

    try {
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final queueSnap = await transaction.get(queueRef);

          late final int newIssued;
          late final int nowServing;
          late final int newWaiting;
          late final int avgMinutes;
          late final String resolvedPrefix;
          late final String resolvedName;

          if (!queueSnap.exists) {
            newIssued = 1;
            nowServing = 0;
            newWaiting = 1;
            avgMinutes = 5;
            resolvedPrefix = prefix;
            resolvedName = placeName?.trim().isNotEmpty == true
                ? placeName!.trim()
                : 'Service #$safePlaceId';
            transaction.set(queueRef, {
              'placeId': safePlaceId,
              'rawPlaceId': placeId,
              'placeName': resolvedName,
              'category': category,
              'prefix': resolvedPrefix,
              'lastIssuedNumber': newIssued,
              'nowServingNumber': nowServing,
              'waitingCount': newWaiting,
              'avgServiceMinutes': avgMinutes,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          } else {
            final data = queueSnap.data() ?? <String, dynamic>{};
            final prevIssued =
                (data['lastIssuedNumber'] as num?)?.toInt() ?? 0;
            final prevWaiting = (data['waitingCount'] as num?)?.toInt() ?? 0;
            nowServing = (data['nowServingNumber'] as num?)?.toInt() ?? 0;
            avgMinutes = (data['avgServiceMinutes'] as num?)?.toInt() ?? 5;
            resolvedPrefix = isEmergency
                ? 'EMERGENCY-E'
                : ((data['prefix'] as String?) ?? prefix);
            resolvedName = placeName?.trim().isNotEmpty == true
                ? placeName!.trim()
                : ((data['placeName'] as String?) ?? 'Service #$safePlaceId');
            newIssued = prevIssued + 1;
            newWaiting = prevWaiting + 1;

            transaction.update(queueRef, {
              'lastIssuedNumber': newIssued,
              'waitingCount': newWaiting,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }

          final tokenCode = isEmergency
              ? 'EMERGENCY-E$newIssued'
              : '$resolvedPrefix-$newIssued';
          final peopleAhead = (newIssued - nowServing - 1).clamp(0, 100000);
          final estimatedWait =
              isEmergency ? avgMinutes : (peopleAhead + 1) * avgMinutes;

          final token = QueueTokenModel(
            tokenId: tokenRef.id,
            userId: uid,
            placeId: safePlaceId,
            rawPlaceId: placeId,
            placeName: resolvedName,
            category: category,
            queueType: queueType,
            tokenNumber: tokenCode,
            positionNumber: newIssued,
            status: 'waiting',
            estimatedWaitMinutes: estimatedWait,
            isEmergency: isEmergency,
            patientName:
                (patientName != null && patientName.trim().isNotEmpty)
                    ? patientName.trim()
                    : _authService.currentUserDisplayName,
            createdAt: DateTime.now(),
          );

          transaction.set(tokenRef, token.toFirestore());
          createdToken = token;
        } catch (e, st) {
          innerError = e;
          innerStack = st;
          debugPrint('QueueRepository.joinQueue transaction error: $e\n$st');
          rethrow;
        }
      });
    } catch (e, st) {
      final rootError = innerError ?? e;
      final rootStack = innerStack ?? st;
      debugPrint(
        'QueueRepository.joinQueue failed: $rootError (outer: $e)\n$rootStack',
      );
      throw BookingException(BookingRepository.friendlyErrorMessage(rootError));
    }

    if (createdToken == null) {
      throw const BookingException('Could not generate queue token.');
    }
    return createdToken!;
  }

  /// Watches real-time updates for `queues/{placeId}`.
  Stream<QueueDocumentModel?> watchQueue(String placeId) {
    if (!_isReady) return Stream.value(null);
    final safePlaceId = docIdFor(placeId);
    return _firestore
        .collection('queues')
        .doc(safePlaceId)
        .snapshots()
        .map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return QueueDocumentModel.fromFirestore(doc.data()!, doc.id);
    });
  }

  /// Watches all active/available queue documents (used for dashboard & QueueBot context).
  Stream<List<QueueDocumentModel>> watchAllQueues({int limit = 25}) {
    if (!_isReady) return Stream.value(const []);
    return _firestore
        .collection('queues')
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => QueueDocumentModel.fromFirestore(d.data(), d.id))
            .toList());
  }

  /// Watches the signed-in user's tokens from Firestore.
  Stream<List<QueueTokenModel>> watchMyTokens() {
    if (!_isReady) return Stream.value(const []);
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) return Stream.value(const []);
    return _firestore
        .collection('tokens')
        .where('userId', isEqualTo: uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => QueueTokenModel.fromFirestore(d.data(), d.id))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> cancelToken(String tokenId) async {
    if (!_isReady) throw Exception('Firebase is not initialized.');
    await _firestore.collection('tokens').doc(tokenId).update({
      'status': 'cancelled',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Seeds sample queue documents only if missing so newly viewed venues have live state.
  Future<void> seedSampleQueuesIfNeeded() async {
    if (!_isReady) return;
    if (_authService.currentUserId == null) return;

    const samples = [
      {
        'id': 'sample_hospital_apollo',
        'placeName': 'Apollo Multi-Specialty Hospital',
        'category': 'Hospital',
        'prefix': 'H',
        'avgServiceMinutes': 5,
      },
      {
        'id': 'sample_temple_tirumala',
        'placeName': 'Sri Venkateswara Swamy Temple (Tirumala)',
        'category': 'Temple',
        'prefix': 'T',
        'avgServiceMinutes': 3,
      },
      {
        'id': 'sample_restaurant_murugan',
        'placeName': 'Murugan Idli Shop',
        'category': 'Restaurant',
        'prefix': 'R',
        'avgServiceMinutes': 4,
      },
      {
        'id': 'sample_govt_rto',
        'placeName': 'Regional Transport Office (RTO Central)',
        'category': 'Govt Office',
        'prefix': 'G',
        'avgServiceMinutes': 4,
      },
    ];

    for (final sample in samples) {
      final id = sample['id'] as String;
      final docRef = _firestore.collection('queues').doc(id);
      try {
        final snap = await docRef.get();
        if (!snap.exists) {
          await docRef.set({
            'placeId': id,
            'rawPlaceId': id,
            'placeName': sample['placeName'],
            'category': sample['category'],
            'prefix': sample['prefix'],
            // Keep initial counters compliant with firestore.rules create policy.
            'lastIssuedNumber': 1,
            'nowServingNumber': 0,
            'waitingCount': 1,
            'avgServiceMinutes': sample['avgServiceMinutes'],
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      } catch (_) {
        // Ignore seed permission/network errors quietly.
      }
    }
  }
}
