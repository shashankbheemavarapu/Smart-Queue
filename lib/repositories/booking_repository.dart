import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/booking_model.dart';
import '../services/auth_service.dart';
import 'queue_repository.dart';

/// User-facing exception thrown by [BookingRepository].
class BookingException implements Exception {
  final String message;
  final String? code;

  const BookingException(this.message, {this.code});

  @override
  String toString() => message;
}

class BookingRepository {
  final FirebaseFirestore? _injectedFirestore;
  final AuthService _authService;

  BookingRepository({FirebaseFirestore? firestore, AuthService? authService})
    : _injectedFirestore = firestore,
      _authService = authService ?? AuthService();

  bool get _isReady => Firebase.apps.isNotEmpty || _injectedFirestore != null;

  FirebaseFirestore get _firestore =>
      _injectedFirestore ?? FirebaseFirestore.instance;

  /// Validates booking inputs and checks that the selected date/slot is not in the past.
  static void validateBookingSlot({
    required String placeId,
    required DateTime bookingDate,
    required String timeSlot,
    DateTime? now,
  }) {
    if (placeId.trim().isEmpty) {
      throw const BookingException('Invalid destination selected.');
    }
    final trimmedSlot = timeSlot.trim();
    if (trimmedSlot.isEmpty) {
      throw const BookingException('Please select a booking time slot.');
    }

    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final selectedDay = DateTime(
      bookingDate.year,
      bookingDate.month,
      bookingDate.day,
    );
    if (selectedDay.isBefore(today)) {
      throw const BookingException(
        'Cannot book a slot for a past date. Please choose today or an upcoming date.',
      );
    }

    // If booking for today and slot is formatted like "11:00 AM", ensure it hasn't passed.
    if (selectedDay.isAtSameMomentAs(today)) {
      final slotMatch = RegExp(
        r'^(\d{1,2}):(\d{2})\s*(AM|PM)$',
        caseSensitive: false,
      ).firstMatch(trimmedSlot);
      if (slotMatch != null) {
        var hour = int.parse(slotMatch.group(1)!);
        final minute = int.parse(slotMatch.group(2)!);
        final meridiem = slotMatch.group(3)!.toUpperCase();
        if (meridiem == 'PM' && hour != 12) hour += 12;
        if (meridiem == 'AM' && hour == 12) hour = 0;
        final slotDateTime = DateTime(
          bookingDate.year,
          bookingDate.month,
          bookingDate.day,
          hour,
          minute,
        );
        if (slotDateTime.isBefore(current)) {
          throw const BookingException(
            'This time slot has already passed today. Please pick a later slot or tomorrow.',
          );
        }
      }
    }
  }

  /// Checks whether [existingBookings] already contains an active booking for the same slot.
  static bool hasDuplicateSlotBooking({
    required Iterable<BookingModel> existingBookings,
    required String placeId,
    required String bookingType,
    required DateTime bookingDate,
    required String timeSlot,
  }) {
    final safePlaceId = QueueRepository.docIdFor(placeId);
    final normalizedSlot = timeSlot.trim().toLowerCase();
    return existingBookings.any((b) {
      if (b.status.toLowerCase() == 'cancelled') return false;
      if (b.placeId != safePlaceId || b.bookingType != bookingType) {
        return false;
      }
      final sameDay =
          b.bookingDate.year == bookingDate.year &&
          b.bookingDate.month == bookingDate.month &&
          b.bookingDate.day == bookingDate.day;
      return sameDay && b.timeSlot.trim().toLowerCase() == normalizedSlot;
    });
  }

  static String friendlyErrorMessage(Object error) {
    if (error is BookingException) return error.message;
    if (error is FirebaseException) {
      switch (error.code) {
        case 'permission-denied':
          return 'Booking permission denied by Firestore. Please ensure you are signed in and Firestore security rules are deployed.';
        case 'unauthenticated':
          return 'Your session expired. Please sign in again to complete your booking.';
        case 'unavailable':
          return 'Firestore is temporarily unreachable. Please check your internet connection and retry.';
        case 'aborted':
          return 'Queue state changed while booking. Please tap Book again.';
        case 'failed-precondition':
          return 'Queue setup could not complete. Please refresh and try again.';
        default:
          return error.message ?? 'Firestore error (${error.code}).';
      }
    }
    final text = error.toString();
    if (text.contains('converted Future')) {
      return 'Could not complete the Firestore transaction. Verify your sign-in session, network connection, and deployed Firestore rules.';
    }
    return text;
  }

  Future<BookingModel> createBooking({
    required String placeId,
    required String placeName,
    required String bookingType,
    required String tierOrTable,
    required DateTime bookingDate,
    required String timeSlot,
    int partySize = 1,
    double amount = 0.0,
    List<Map<String, dynamic>> cartItems = const [],
  }) async {
    if (!_isReady) {
      throw const BookingException('Firebase is not initialized.');
    }
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) {
      throw const BookingException('Please sign in to confirm your booking.');
    }

    validateBookingSlot(
      placeId: placeId,
      bookingDate: bookingDate,
      timeSlot: timeSlot,
    );
    if (partySize < 1) {
      throw const BookingException('Party size must be at least 1.');
    }
    if (amount < 0) {
      throw const BookingException('Booking amount cannot be negative.');
    }
    if (bookingType != 'temple_darshan' && bookingType != 'restaurant_table') {
      throw BookingException('Unsupported booking type: $bookingType');
    }

    final safePlaceId = QueueRepository.docIdFor(placeId);

    // Prevent duplicate booking for the same place, date, and slot.
    try {
      final existingSnap = await _firestore
          .collection('bookings')
          .where('userId', isEqualTo: uid)
          .get();
      final existing = existingSnap.docs.map(
        (d) => BookingModel.fromFirestore(d.data(), d.id),
      );
      if (hasDuplicateSlotBooking(
        existingBookings: existing,
        placeId: safePlaceId,
        bookingType: bookingType,
        bookingDate: bookingDate,
        timeSlot: timeSlot,
      )) {
        throw const BookingException(
          'You already have a confirmed booking for this time slot.',
        );
      }
    } on BookingException {
      rethrow;
    } catch (e, st) {
      debugPrint('BookingRepository duplicate check failed: $e\n$st');
      throw BookingException(friendlyErrorMessage(e));
    }

    final bookingRef = _firestore.collection('bookings').doc();
    final queueRef = _firestore.collection('queues').doc(safePlaceId);
    final tokenRef = _firestore.collection('tokens').doc();
    final isTemple = bookingType == 'temple_darshan';
    final prefix = isTemple ? 'T' : 'R';

    BookingModel? createdBooking;
    Object? innerError;
    StackTrace? innerStack;

    try {
      // Use void transaction result so cloud_firestore_web never attempts to jsify BookingModel.
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final queueSnap = await transaction.get(queueRef);

          late final int newIssued;
          late final int nowServing;
          late final int newWaiting;
          late final int avgMinutes;

          if (!queueSnap.exists) {
            newIssued = 1;
            nowServing = 0;
            newWaiting = 1;
            avgMinutes = isTemple ? 3 : 5;
            transaction.set(queueRef, {
              'placeId': safePlaceId,
              'rawPlaceId': placeId,
              'placeName': placeName,
              'category': isTemple ? 'Temple' : 'Restaurant',
              'prefix': prefix,
              'lastIssuedNumber': newIssued,
              'nowServingNumber': nowServing,
              'waitingCount': newWaiting,
              'avgServiceMinutes': avgMinutes,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          } else {
            final data = queueSnap.data() ?? <String, dynamic>{};
            if (data['lastIssuedNumber'] is! num ||
                data['waitingCount'] is! num ||
                data['nowServingNumber'] is! num) {
              throw const BookingException(
                'Queue document is missing required counter fields.',
              );
            }
            final prevIssued = (data['lastIssuedNumber'] as num).toInt();
            final prevWaiting = (data['waitingCount'] as num).toInt();
            nowServing = (data['nowServingNumber'] as num).toInt();
            avgMinutes = (data['avgServiceMinutes'] as num?)?.toInt() ?? 5;
            newIssued = prevIssued + 1;
            newWaiting = prevWaiting + 1;
            transaction.update(queueRef, {
              'lastIssuedNumber': newIssued,
              'waitingCount': newWaiting,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }

          final tokenCode = '$prefix-$newIssued';
          final booking = BookingModel(
            bookingId: bookingRef.id,
            userId: uid,
            placeId: safePlaceId,
            placeName: placeName,
            bookingType: bookingType,
            tierOrTable: tierOrTable,
            bookingDate: bookingDate,
            timeSlot: timeSlot,
            partySize: partySize,
            tokenNumber: tokenCode,
            status: 'confirmed',
            amount: amount,
            cartItems: cartItems,
            createdAt: DateTime.now(),
          );

          transaction.set(bookingRef, booking.toFirestore());
          transaction.set(tokenRef, {
            'userId': uid,
            'placeId': safePlaceId,
            'rawPlaceId': placeId,
            'placeName': placeName,
            'category': isTemple ? 'Temple' : 'Restaurant',
            'queueType': '$tierOrTable • $timeSlot',
            'tokenNumber': tokenCode,
            'positionNumber': newIssued,
            'status': 'waiting',
            'estimatedWaitMinutes':
                (newIssued - nowServing).clamp(1, 100000) * avgMinutes,
            'isEmergency': false,
            'patientName': _authService.currentUserDisplayName,
            'createdAt': FieldValue.serverTimestamp(),
          });

          createdBooking = booking;
        } catch (e, st) {
          innerError = e;
          innerStack = st;
          debugPrint(
            'BookingRepository.createBooking inner transaction error: $e\n$st',
          );
          rethrow;
        }
      });
    } catch (e, st) {
      final rootError = innerError ?? e;
      final rootStack = innerStack ?? st;
      debugPrint(
        'BookingRepository.createBooking failed: $rootError (outer: $e)\n$rootStack',
      );
      throw BookingException(friendlyErrorMessage(rootError));
    }

    if (createdBooking == null) {
      throw const BookingException(
        'Booking could not be finalized. Please try again.',
      );
    }
    return createdBooking!;
  }

  Future<void> cancelBooking(String bookingId) async {
    if (!_isReady) throw const BookingException('Firebase is not initialized.');
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) {
      throw const BookingException('Please sign in to cancel your booking.');
    }

    final bookingRef = _firestore.collection('bookings').doc(bookingId);
    final preview = await bookingRef.get();
    if (!preview.exists || preview.data() == null) {
      throw const BookingException('Booking not found.');
    }
    final pData = preview.data()!;
    if (pData['userId'] != uid) {
      throw const BookingException(
        'Unauthorized: you can only cancel your own bookings.',
      );
    }

    final safePlaceId = (pData['placeId'] as String?) ?? '';
    final tokenNum = (pData['tokenNumber'] as String?) ?? '';
    String? matchingTokenId;
    if (safePlaceId.isNotEmpty && tokenNum.isNotEmpty) {
      final tokenSnap = await _firestore
          .collection('tokens')
          .where('userId', isEqualTo: uid)
          .get();
      for (final d in tokenSnap.docs) {
        final t = d.data();
        if (t['placeId'] == safePlaceId &&
            t['tokenNumber'] == tokenNum &&
            QueueRepository.isTokenActive((t['status'] as String?) ?? '')) {
          matchingTokenId = d.id;
          break;
        }
      }
    }

    Object? innerError;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        try {
          final snap = await transaction.get(bookingRef);
          if (!snap.exists || snap.data() == null) {
            throw const BookingException('Booking not found.');
          }
          final bData = snap.data()!;
          if (bData['userId'] != uid) {
            throw const BookingException('Unauthorized cancellation request.');
          }
          if (bData['status'] == 'cancelled') {
            throw const BookingException('Booking is already cancelled.');
          }

          final tokenRef = matchingTokenId != null
              ? _firestore.collection('tokens').doc(matchingTokenId)
              : null;
          final queueRef = safePlaceId.isNotEmpty
              ? _firestore.collection('queues').doc(safePlaceId)
              : null;
          final lockRef = queueRef?.collection('active_users').doc(uid);

          final tokenSnap = tokenRef != null
              ? await transaction.get(tokenRef)
              : null;
          final queueSnap = queueRef != null
              ? await transaction.get(queueRef)
              : null;
          final lockSnap = lockRef != null
              ? await transaction.get(lockRef)
              : null;

          transaction.update(bookingRef, {
            'status': 'cancelled',
            'updatedAt': FieldValue.serverTimestamp(),
          });

          bool tokenCancelled = false;
          if (tokenRef != null &&
              tokenSnap != null &&
              tokenSnap.exists &&
              tokenSnap.data() != null &&
              QueueRepository.isTokenActive(
                (tokenSnap.data()!['status'] as String?) ?? '',
              )) {
            transaction.update(tokenRef, {
              'status': 'cancelled',
              'cancelReason': 'Booking cancelled by user',
              'updatedAt': FieldValue.serverTimestamp(),
            });
            tokenCancelled = true;
          }

          if (tokenCancelled &&
              queueRef != null &&
              queueSnap != null &&
              queueSnap.exists &&
              queueSnap.data() != null) {
            final prevWaiting =
                (queueSnap.data()!['waitingCount'] as num?)?.toInt() ?? 0;
            if (prevWaiting >= 1) {
              transaction.update(queueRef, {
                'waitingCount': QueueRepository.decrementedWaitingCount(
                  prevWaiting,
                ),
                'lastCancelledTokenId': matchingTokenId,
                'updatedAt': FieldValue.serverTimestamp(),
              });
            }
          }

          if (lockRef != null &&
              lockSnap != null &&
              lockSnap.exists &&
              lockSnap.data()?['tokenId'] == matchingTokenId) {
            transaction.delete(lockRef);
          }
        } catch (e) {
          innerError = e;
          rethrow;
        }
      });
    } catch (e) {
      throw BookingException(friendlyErrorMessage(innerError ?? e));
    }
  }

  Stream<List<BookingModel>> watchMyBookings() {
    if (!_isReady) return Stream.value(const []);
    final uid = _authService.currentUserId;
    if (uid == null || uid.isEmpty) return Stream.value(const []);

    return _firestore
        .collection('bookings')
        .where('userId', isEqualTo: uid)
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map((d) => BookingModel.fromFirestore(d.data(), d.id))
              .toList();
          list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return list;
        });
  }
}
