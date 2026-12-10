import 'package:cloud_firestore/cloud_firestore.dart';

/// Represents a temple darshan or restaurant reservation stored in `bookings/{id}`.
class BookingModel {
  final String bookingId;
  final String userId;
  final String placeId;
  final String placeName;
  final String bookingType; // 'temple_darshan' | 'restaurant_table'
  final String tierOrTable;
  final DateTime bookingDate;
  final String timeSlot;
  final int partySize;
  final String tokenNumber;
  final String status; // 'confirmed' | 'cancelled'
  final double amount;
  final List<Map<String, dynamic>> cartItems;
  final DateTime createdAt;

  const BookingModel({
    required this.bookingId,
    required this.userId,
    required this.placeId,
    required this.placeName,
    required this.bookingType,
    required this.tierOrTable,
    required this.bookingDate,
    required this.timeSlot,
    required this.partySize,
    required this.tokenNumber,
    required this.status,
    required this.amount,
    this.cartItems = const [],
    required this.createdAt,
  });

  factory BookingModel.fromFirestore(
    Map<String, dynamic> data,
    String id,
  ) {
    final rawCart = data['cartItems'];
    final parsedCart = rawCart is List
        ? rawCart
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];

    return BookingModel(
      bookingId: id,
      userId: (data['userId'] as String?) ?? '',
      placeId: (data['placeId'] as String?) ?? '',
      placeName: (data['placeName'] as String?) ?? '',
      bookingType: (data['bookingType'] as String?) ?? 'temple_darshan',
      tierOrTable: (data['tierOrTable'] as String?) ?? 'Standard',
      bookingDate:
          (data['bookingDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      timeSlot: (data['timeSlot'] as String?) ?? '',
      partySize: (data['partySize'] as num?)?.toInt() ?? 1,
      tokenNumber: (data['tokenNumber'] as String?) ?? '',
      status: (data['status'] as String?) ?? 'confirmed',
      amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
      cartItems: parsedCart,
      createdAt:
          (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      'placeId': placeId,
      'placeName': placeName,
      'bookingType': bookingType,
      'tierOrTable': tierOrTable,
      'bookingDate': Timestamp.fromDate(bookingDate),
      'timeSlot': timeSlot,
      'partySize': partySize,
      'tokenNumber': tokenNumber,
      'status': status,
      'amount': amount,
      if (cartItems.isNotEmpty) 'cartItems': cartItems,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
