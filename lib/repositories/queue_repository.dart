import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/queue_token_model.dart';
import '../services/auth_service.dart';
import 'booking_repository.dart' show BookingException, BookingRepository;

class QueueRepository {
  final FirebaseFirestore? _injectedFirestore;
  final AuthService _authService;

  QueueRepository({FirebaseFirestore? firestore, AuthService? authService})
    : _injectedFirestore = firestore,
      _authService = authService ?? AuthService();

  bool get _isReady => Firebase.apps.isNotEmpty || _injectedFirestore != null;

  FirebaseFirestore get _firestore =>
      _injectedFirestore ?? FirebaseFirestore.instance;

  /// Converts arbitrary place IDs (e.g. `node/12345`) into valid Firestore doc IDs.
  static String docIdFor(String placeId) => placeId.trim().replaceAll('/', '_');

  static String _prefixFor(String category, bool isEmergency) {
    if (isEmergency) return 'EMERGENCY-E';
    final trimmed = category.trim();
    if (trimmed.isEmpty) return 'Q';
    return trimmed.substring(0, 1).toUpperCase();
  }

  static bool isTokenActive(String status) =>
      status == 'waiting' || status == 'serving';

  static int decrementedWaitingCount(int currentWaiting) =>
      currentWaiting > 0 ? currentWaiting - 1 : 0;

  static QueueTokenModel? findActiveTokenForPlace(
    Iterable<QueueTokenModel> tokens,
    String placeId,
  ) {
    final safePlaceId = docIdFor(placeId);
    for (final token in tokens) {
      if (token.placeId == safePlaceId && isTokenActive(token.status)) {
        return token;
      }
    }
    return null;
  }

  /// Atomically increments `queues/{placeId}` and issues a `tokens/{tokenId}` doc
  /// while preventing duplicate active (`waiting`/`serving`) tokens per user & place.
  Future<QueueTokenModel> joinQueue(
    String placeId, {
    String? placeName,
    String category = 'Hospital',
    String queueType = 'General Consultation',
    String? patientName,
    bool isEmergency = false,
  }) async {
    if (!_isReady) {
      throw const BookingException('Firebase is not initialized.');
    }
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) {
      throw const BookingException('Please sign in to join a queue.');
    }

    final safePlaceId = docIdFor(placeId);
    // Pre-transaction check catches pre-existing tokens without active_users locks.
    try {
      final existingSnap = await _firestore
          .collection('tokens')
          .where('userId', isEqualTo: uid)
          .get();
      final existingTokens = existingSnap.docs.map(
        (d) => QueueTokenModel.fromFirestore(d.data(), d.id),
      );
      final active = findActiveTokenForPlace(existingTokens, safePlaceId);
      if (active != null) {
        throw BookingException(
          'You already have an active token (${active.tokenNumber}) for ${active.placeName}.',
        );
      }
    } on BookingException {
      rethrow;
    } catch (e, st) {
      debugPrint(
        'QueueRepository.joinQueue duplicate pre-check failed: $e\n$st',
      );
      throw BookingException(BookingRepository.friendlyErrorMessage(e));
    }

    final queueRef = _firestore.collection('queues').doc(safePlaceId);
    final lockRef = queueRef.collection('active_users').doc(uid);
    final tokenRef = _firestore.collection('tokens').doc();
    final prefix = _prefixFor(category, isEmergency);

    QueueTokenModel? createdToken;
    Object? innerError;
    StackTrace? innerStack;

    try {
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final queueSnap = await transaction.get(queueRef);
          final lockSnap = await transaction.get(lockRef);

          if (lockSnap.exists) {
            final lockData = lockSnap.data() ?? <String, dynamic>{};
            final existingTokenId = lockData['tokenId']?.toString() ?? '';
            if (existingTokenId.isNotEmpty) {
              final existingTokenSnap = await transaction.get(
                _firestore.collection('tokens').doc(existingTokenId),
              );
              if (existingTokenSnap.exists) {
                final existingData =
                    existingTokenSnap.data() ?? <String, dynamic>{};
                final existingStatus =
                    (existingData['status'] as String?) ?? 'waiting';
                if (isTokenActive(existingStatus)) {
                  final existingNum =
                      (existingData['tokenNumber'] as String?) ?? 'active';
                  throw BookingException(
                    'You already have an active token ($existingNum) at this queue.',
                  );
                }
              }
            }
          }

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
              'queueStatus': 'open',
              'kitchenStatus': 'idle',
              'updatedAt': FieldValue.serverTimestamp(),
            });
          } else {
            final data = queueSnap.data() ?? <String, dynamic>{};
            final qStatus = (data['queueStatus'] as String?) ?? 'open';
            if (qStatus != 'open') {
              throw BookingException(
                'This queue is currently $qStatus and not accepting new tokens.',
              );
            }
            final prevIssued = (data['lastIssuedNumber'] as num?)?.toInt() ?? 0;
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
          final estimatedWait = isEmergency
              ? avgMinutes
              : (peopleAhead + 1) * avgMinutes;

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
            patientName: (patientName != null && patientName.trim().isNotEmpty)
                ? patientName.trim()
                : _authService.currentUserDisplayName,
            createdAt: DateTime.now(),
          );

          transaction.set(tokenRef, token.toFirestore());
          transaction.set(lockRef, {
            'userId': uid,
            'placeId': safePlaceId,
            'tokenId': tokenRef.id,
            'tokenNumber': tokenCode,
            'status': 'waiting',
            'updatedAt': FieldValue.serverTimestamp(),
          });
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
    return _firestore.collection('queues').doc(safePlaceId).snapshots().map((
      doc,
    ) {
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
        .map(
          (snap) => snap.docs
              .map((d) => QueueDocumentModel.fromFirestore(d.data(), d.id))
              .toList(),
        );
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

  Future<void> cancelToken(String tokenId, {String? reason}) async {
    if (!_isReady) {
      throw const BookingException('Firebase is not initialized.');
    }
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) {
      throw const BookingException('Please sign in to cancel your token.');
    }

    final tokenRef = _firestore.collection('tokens').doc(tokenId);
    Object? innerError;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final tokenSnap = await transaction.get(tokenRef);
          if (!tokenSnap.exists || tokenSnap.data() == null) {
            throw const BookingException('Token not found.');
          }
          final tData = tokenSnap.data()!;
          if (tData['userId'] != uid) {
            throw const BookingException(
              'Unauthorized: you can only cancel your own queue tokens.',
            );
          }
          final currentStatus = (tData['status'] as String?) ?? 'waiting';
          if (!isTokenActive(currentStatus)) {
            throw BookingException(
              'Token is already $currentStatus and cannot be cancelled.',
            );
          }
          final safePlaceId = (tData['placeId'] as String?) ?? '';
          final queueRef = _firestore.collection('queues').doc(safePlaceId);
          final lockRef = queueRef.collection('active_users').doc(uid);

          final queueSnap = await transaction.get(queueRef);
          final lockSnap = await transaction.get(lockRef);

          transaction.update(tokenRef, {
            'status': 'cancelled',
            'cancelReason': (reason != null && reason.trim().isNotEmpty)
                ? reason.trim()
                : 'Cancelled by user',
            'updatedAt': FieldValue.serverTimestamp(),
          });

          if (queueSnap.exists && queueSnap.data() != null) {
            final qData = queueSnap.data()!;
            final prevWaiting = (qData['waitingCount'] as num?)?.toInt() ?? 0;
            if (prevWaiting >= 1) {
              transaction.update(queueRef, {
                'waitingCount': decrementedWaitingCount(prevWaiting),
                'lastCancelledTokenId': tokenId,
                'updatedAt': FieldValue.serverTimestamp(),
              });
            }
          }

          if (lockSnap.exists && lockSnap.data()?['tokenId'] == tokenId) {
            transaction.delete(lockRef);
          }
        } catch (e) {
          innerError = e;
          rethrow;
        }
      });
    } catch (e) {
      throw BookingException(
        BookingRepository.friendlyErrorMessage(innerError ?? e),
      );
    }
  }

  Future<String> _requireStaff() async {
    if (!_isReady) {
      throw const BookingException('Firebase is not initialized.');
    }
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) {
      throw const BookingException('Please sign in with a staff account.');
    }
    final isStaff = await _authService.isStaffUser();
    if (!isStaff) {
      throw const BookingException(
        'Unauthorized: staff privileges are required for this action.',
      );
    }
    return uid;
  }

  /// Streams all tokens for a queue (intended for authorized staff view).
  Stream<List<QueueTokenModel>> watchQueueTokens(String placeId) {
    if (!_isReady) return Stream.value(const []);
    final safePlaceId = docIdFor(placeId);
    return _firestore
        .collection('tokens')
        .where('placeId', isEqualTo: safePlaceId)
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map((d) => QueueTokenModel.fromFirestore(d.data(), d.id))
              .toList();
          list.sort((a, b) => a.positionNumber.compareTo(b.positionNumber));
          return list;
        });
  }

  /// Advances the queue by marking the next waiting token as `serving` and
  /// updating `nowServingNumber` atomically.
  Future<QueueTokenModel?> callNextToken(String placeId) async {
    final staffUid = await _requireStaff();
    final safePlaceId = docIdFor(placeId);

    final waitingSnap = await _firestore
        .collection('tokens')
        .where('placeId', isEqualTo: safePlaceId)
        .get();
    final candidates =
        waitingSnap.docs
            .map((d) => QueueTokenModel.fromFirestore(d.data(), d.id))
            .where((t) => t.status == 'waiting')
            .toList()
          ..sort((a, b) {
            if (a.isEmergency != b.isEmergency) {
              return a.isEmergency ? -1 : 1;
            }
            return a.positionNumber.compareTo(b.positionNumber);
          });

    if (candidates.isEmpty) return null;
    final nextCandidate = candidates.first;
    final tokenRef = _firestore.collection('tokens').doc(nextCandidate.tokenId);
    final queueRef = _firestore.collection('queues').doc(safePlaceId);

    QueueTokenModel? promoted;
    Object? innerError;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final queueSnap = await transaction.get(queueRef);
          final tokenSnap = await transaction.get(tokenRef);
          if (!queueSnap.exists || queueSnap.data() == null) {
            throw const BookingException('Queue not found.');
          }
          if (!tokenSnap.exists || tokenSnap.data() == null) {
            throw const BookingException('Next token no longer exists.');
          }
          final tData = tokenSnap.data()!;
          if (tData['status'] != 'waiting') {
            throw const BookingException(
              'Queue changed concurrently. Please tap Call Next again.',
            );
          }
          final qData = queueSnap.data()!;
          final prevServing = (qData['nowServingNumber'] as num?)?.toInt() ?? 0;
          final tokenPos = (tData['positionNumber'] as num?)?.toInt() ?? 0;
          final nextServing = tokenPos > prevServing ? tokenPos : prevServing;

          transaction.update(tokenRef, {
            'status': 'serving',
            'servedBy': staffUid,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          transaction.update(queueRef, {
            'nowServingNumber': nextServing,
            'updatedAt': FieldValue.serverTimestamp(),
          });

          promoted = QueueTokenModel.fromFirestore({
            ...tData,
            'status': 'serving',
          }, tokenSnap.id);
        } catch (e) {
          innerError = e;
          rethrow;
        }
      });
    } catch (e) {
      throw BookingException(
        BookingRepository.friendlyErrorMessage(innerError ?? e),
      );
    }
    return promoted;
  }

  /// Marks a token as `completed`, decrements `waitingCount` if still active,
  /// and clears the user's active lock.
  Future<void> completeToken(String placeId, String tokenId) async {
    final staffUid = await _requireStaff();
    final safePlaceId = docIdFor(placeId);
    final tokenRef = _firestore.collection('tokens').doc(tokenId);
    final queueRef = _firestore.collection('queues').doc(safePlaceId);

    Object? innerError;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final tokenSnap = await transaction.get(tokenRef);
          final queueSnap = await transaction.get(queueRef);
          if (!tokenSnap.exists || tokenSnap.data() == null) {
            throw const BookingException('Token not found.');
          }
          final tData = tokenSnap.data()!;
          final currentStatus = (tData['status'] as String?) ?? 'waiting';
          if (currentStatus == 'completed') return;

          final tokenUserId = (tData['userId'] as String?) ?? '';
          final lockRef = queueRef.collection('active_users').doc(tokenUserId);
          final lockSnap = tokenUserId.isNotEmpty
              ? await transaction.get(lockRef)
              : null;

          transaction.update(tokenRef, {
            'status': 'completed',
            'servedBy': staffUid,
            'updatedAt': FieldValue.serverTimestamp(),
          });

          if (queueSnap.exists && queueSnap.data() != null) {
            final qData = queueSnap.data()!;
            final prevServing =
                (qData['nowServingNumber'] as num?)?.toInt() ?? 0;
            final prevWaiting = (qData['waitingCount'] as num?)?.toInt() ?? 0;
            final tokenPos = (tData['positionNumber'] as num?)?.toInt() ?? 0;
            final nextServing = tokenPos > prevServing ? tokenPos : prevServing;
            final nextWaiting = isTokenActive(currentStatus)
                ? decrementedWaitingCount(prevWaiting)
                : prevWaiting;

            transaction.update(queueRef, {
              'nowServingNumber': nextServing,
              'waitingCount': nextWaiting,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }

          if (lockSnap != null &&
              lockSnap.exists &&
              lockSnap.data()?['tokenId'] == tokenId) {
            transaction.delete(lockRef);
          }
        } catch (e) {
          innerError = e;
          rethrow;
        }
      });
    } catch (e) {
      throw BookingException(
        BookingRepository.friendlyErrorMessage(innerError ?? e),
      );
    }
  }

  /// Skips or cancels a token by staff with a mandatory reason.
  Future<void> skipOrCancelTokenByStaff(
    String placeId,
    String tokenId, {
    required String newStatus, // 'skipped' | 'cancelled'
    required String reason,
  }) async {
    if (newStatus != 'skipped' && newStatus != 'cancelled') {
      throw BookingException('Unsupported staff status: $newStatus');
    }
    if (reason.trim().isEmpty) {
      throw const BookingException(
        'Please provide a reason before proceeding.',
      );
    }
    final staffUid = await _requireStaff();
    final safePlaceId = docIdFor(placeId);
    final tokenRef = _firestore.collection('tokens').doc(tokenId);
    final queueRef = _firestore.collection('queues').doc(safePlaceId);

    Object? innerError;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final tokenSnap = await transaction.get(tokenRef);
          final queueSnap = await transaction.get(queueRef);
          if (!tokenSnap.exists || tokenSnap.data() == null) {
            throw const BookingException('Token not found.');
          }
          final tData = tokenSnap.data()!;
          final currentStatus = (tData['status'] as String?) ?? 'waiting';
          final tokenUserId = (tData['userId'] as String?) ?? '';
          final lockRef = queueRef.collection('active_users').doc(tokenUserId);
          final lockSnap = tokenUserId.isNotEmpty
              ? await transaction.get(lockRef)
              : null;

          transaction.update(tokenRef, {
            'status': newStatus,
            'cancelReason': reason.trim(),
            'servedBy': staffUid,
            'updatedAt': FieldValue.serverTimestamp(),
          });

          if (queueSnap.exists && queueSnap.data() != null) {
            final qData = queueSnap.data()!;
            final prevServing =
                (qData['nowServingNumber'] as num?)?.toInt() ?? 0;
            final prevWaiting = (qData['waitingCount'] as num?)?.toInt() ?? 0;
            final tokenPos = (tData['positionNumber'] as num?)?.toInt() ?? 0;
            final nextServing =
                (currentStatus == 'serving' && tokenPos > prevServing)
                ? tokenPos
                : prevServing;
            final nextWaiting = isTokenActive(currentStatus)
                ? decrementedWaitingCount(prevWaiting)
                : prevWaiting;
            transaction.update(queueRef, {
              'nowServingNumber': nextServing,
              'waitingCount': nextWaiting,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }

          if (lockSnap != null &&
              lockSnap.exists &&
              lockSnap.data()?['tokenId'] == tokenId) {
            transaction.delete(lockRef);
          }
        } catch (e) {
          innerError = e;
          rethrow;
        }
      });
    } catch (e) {
      throw BookingException(
        BookingRepository.friendlyErrorMessage(innerError ?? e),
      );
    }
  }

  /// Updates queue status (`open` | `paused` | `closed`) or kitchen stage.
  Future<void> updateQueueControl(
    String placeId, {
    String? queueStatus,
    String? kitchenStatus,
  }) async {
    await _requireStaff();
    final updates = <String, dynamic>{
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (queueStatus != null) {
      if (!const {'open', 'paused', 'closed'}.contains(queueStatus)) {
        throw BookingException('Invalid queue status: $queueStatus');
      }
      updates['queueStatus'] = queueStatus;
    }
    if (kitchenStatus != null) {
      if (!const {
        'idle',
        'preparing',
        'ready',
        'served',
      }.contains(kitchenStatus)) {
        throw BookingException('Invalid kitchen status: $kitchenStatus');
      }
      updates['kitchenStatus'] = kitchenStatus;
    }
    await _firestore
        .collection('queues')
        .doc(docIdFor(placeId))
        .update(updates);
  }

  Future<void> updateTokenKitchenStatus(
    String tokenId,
    String kitchenStatus,
  ) async {
    final staffUid = await _requireStaff();
    if (!const {
      'queued',
      'preparing',
      'ready',
      'served',
    }.contains(kitchenStatus)) {
      throw BookingException('Invalid kitchen progression: $kitchenStatus');
    }
    await _firestore.collection('tokens').doc(tokenId).update({
      'kitchenStatus': kitchenStatus,
      'servedBy': staffUid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static bool _sampleQueuesSeeded = false;

  /// Seeds sample queue documents only if missing so newly viewed venues have live state.
  Future<void> seedSampleQueuesIfNeeded() async {
    if (_sampleQueuesSeeded) return;
    if (!_isReady) return;
    if (_authService.currentUserId == null) return;
    _sampleQueuesSeeded = true;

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
