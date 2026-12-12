import 'dart:math' as math;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_queue/models/booking_model.dart';
import 'package:smart_queue/models/queue_token_model.dart';
import 'package:smart_queue/repositories/booking_repository.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/theme/app_colors.dart';

import '../../models/restaurant_mock.dart';
import 'digital_smart_token_wallet_screen.dart';

class DiningQueueConfirmationScreen extends StatefulWidget {
  final RestaurantMock restaurant;
  final List<Map<String, dynamic>> cartItems;
  final double totalPrice;

  const DiningQueueConfirmationScreen({
    super.key,
    required this.restaurant,
    required this.cartItems,
    required this.totalPrice,
  });

  @override
  State<DiningQueueConfirmationScreen> createState() =>
      _DiningQueueConfirmationScreenState();
}

class _DiningQueueConfirmationScreenState
    extends State<DiningQueueConfirmationScreen> {
  final BookingRepository _bookingRepo = BookingRepository();
  final QueueRepository _queueRepo = QueueRepository();

  BookingModel? _confirmedBooking;
  bool _isProcessing = false;
  String? _errorMessage;

  Future<void> _confirmPreOrder() async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    try {
      final serializedCart = widget.cartItems.map((c) {
        final item = c['item'] as RestaurantMenuItem;
        final qty = c['qty'] as int;
        return <String, dynamic>{
          'name': item.name,
          'price': item.price,
          'qty': qty,
        };
      }).toList();

      final booking = await _bookingRepo.createBooking(
        placeId: widget.restaurant.id,
        placeName: widget.restaurant.name,
        bookingType: 'restaurant_table',
        tierOrTable: 'Pre-Order (${widget.cartItems.length} items)',
        bookingDate: DateTime.now(),
        timeSlot: 'Next Available',
        partySize: 2,
        amount: widget.totalPrice,
        cartItems: serializedCart,
      );
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _confirmedBooking = booking;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _errorMessage = 'Could not confirm pre-order: $e';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage!),
          backgroundColor: context.colors.error,
        ),
      );
    }
  }

  int? _parseTokenPosition(String tokenCode) {
    final m = RegExp(r'(\d+)$').firstMatch(tokenCode);
    return m != null ? int.tryParse(m.group(1)!) : null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.cardBackground,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: colors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _confirmedBooking != null
              ? 'Live Dining Status'
              : 'Smart Dining Confirmation',
          style: GoogleFonts.poppins(
            color: colors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: _confirmedBooking != null
            ? _buildLiveStatusTracking(_confirmedBooking!)
            : _buildConfirmationPanel(),
      ),
    );
  }

  Widget _buildConfirmationPanel() {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Theme.of(context).dividerColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.restaurant.name,
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              _confirmRow(
                'Current Queue Wait',
                '~${widget.restaurant.waitTimeMinutes} min',
              ),
              const Divider(height: 24),
              _confirmRow('Order Items', '${widget.cartItems.length}'),
              const Divider(height: 24),
              _confirmRow('Booking Status', 'Ready to submit to Firestore'),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFFED7AA)),
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.flash_on, color: Color(0xFFF97316), size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Queue & Kitchen Sync',
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFFC2410C),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Confirming saves your pre-order in Firestore and assigns a live queue token.',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFFEA580C),
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.error.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.error.withValues(alpha: 0.4)),
            ),
            child: Text(
              _errorMessage!,
              style: TextStyle(color: colors.error, fontSize: 13),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Text(
          'Order Summary',
          style: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              ...widget.cartItems.map((c) {
                final RestaurantMenuItem item = c['item'] as RestaurantMenuItem;
                final int qty = c['qty'] as int;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${item.name} x$qty',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                      Text(
                        '₹${(item.price * qty).toInt()}',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total Cost',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    '₹${widget.totalPrice.toInt()}',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFFEA580C),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(25),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFEA580C).withValues(alpha: 0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton(
              onPressed: _isProcessing ? null : _confirmPreOrder,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
              child: _isProcessing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      'Confirm Pre-Order',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _confirmRow(String label, String val) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 13.5,
              color: context.colors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Text(
          val,
          style: GoogleFonts.poppins(
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
            color: context.colors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildLiveStatusTracking(BookingModel booking) {
    final colors = context.colors;
    final myPosition = _parseTokenPosition(booking.tokenNumber);

    return StreamBuilder<QueueDocumentModel?>(
      stream: Firebase.apps.isEmpty
          ? Stream.value(null)
          : _queueRepo.watchQueue(booking.placeId),
      builder: (context, snapshot) {
        final queue = snapshot.data;
        final int? ahead = (queue != null && myPosition != null)
            ? math.max(0, myPosition - queue.nowServingNumber - 1)
            : null;
        final String aheadLabel = ahead != null
            ? '#$ahead ahead'
            : 'Unavailable';
        final String estLabel = (ahead != null && queue != null)
            ? '${ahead * queue.avgServiceMinutes} min'
            : 'Unavailable';
        final String servingLabel = queue?.nowServingToken ?? 'Unavailable';

        final bool hasQueueData = queue != null;
        final bool isApproaching = ahead != null && ahead <= 5;
        final bool isReady = ahead != null && ahead == 0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Theme.of(context).dividerColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    'Token ${booking.tokenNumber}',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Expanded(
                        child: _statCol(
                          'Queue Ahead',
                          aheadLabel,
                          const Color(0xFFEA580C),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 40,
                        color: Theme.of(context).dividerColor,
                      ),
                      Expanded(
                        child: _statCol(
                          'Est. Wait',
                          estLabel,
                          const Color(0xFFF59E0B),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 40,
                        color: Theme.of(context).dividerColor,
                      ),
                      Expanded(
                        child: _statCol(
                          'Now Serving',
                          servingLabel,
                          const Color(0xFF22C55E),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (booking.cartItems.isNotEmpty) ...[
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: colors.cardBackground,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saved Pre-Order Items',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...booking.cartItems.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${entry['name']} x${entry['qty']}',
                              style: TextStyle(color: colors.textSecondary),
                            ),
                            Text(
                              '₹${((entry['price'] as num? ?? 0) * (entry['qty'] as num? ?? 1)).toInt()}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            Text(
              'Booking & Queue Progress',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: colors.cardBackground,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                children: [
                  _statusStep(
                    'Booking Recorded',
                    'Confirmed in Firestore (${booking.bookingId})',
                    true,
                    const Color(0xFF22C55E),
                  ),
                  _statusLine(hasQueueData),
                  _statusStep(
                    'Live Queue & Kitchen Sync',
                    hasQueueData
                        ? 'Serving ${queue.nowServingToken} • Kitchen: ${queue.kitchenStatus.toUpperCase()}'
                        : 'Waiting for restaurant counter update',
                    hasQueueData,
                    const Color(0xFFF97316),
                  ),
                  _statusLine(isApproaching),
                  _statusStep(
                    'Approaching Table Turn',
                    isApproaching
                        ? 'Prepare for seating and kitchen handoff'
                        : 'Triggers when within 5 parties',
                    isApproaching,
                    const Color(0xFF2563EB),
                  ),
                  _statusLine(isReady),
                  _statusStep(
                    'Your Turn',
                    isReady
                        ? 'Counter is ready for ${booking.tokenNumber}'
                        : 'Pending counter advance',
                    isReady,
                    const Color(0xFF22C55E),
                  ),
                ],
              ),
            ),
            if (booking.cartItems.isNotEmpty) ...[
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: colors.cardBackground,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saved Pre-Order Items',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...booking.cartItems.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${entry['name']} x${entry['qty']}',
                              style: TextStyle(color: colors.textSecondary),
                            ),
                            Text(
                              '₹${((entry['price'] as num? ?? 0) * (entry['qty'] as num? ?? 1)).toInt()}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(25),
                ),
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.pop(context);
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DigitalSmartTokenWalletScreen(),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  child: Text(
                    'Track In Wallet',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _statCol(String label, String val, Color color) {
    return Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 10.5,
            color: context.colors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          val,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _statusStep(String title, String desc, bool isActive, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: isActive ? color : Theme.of(context).dividerColor,
            shape: BoxShape.circle,
            border: Border.all(
              color: isActive
                  ? color.withValues(alpha: 0.3)
                  : Colors.transparent,
              width: 4,
            ),
          ),
          child: isActive
              ? const Icon(Icons.check, size: 10, color: Colors.white)
              : null,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: isActive ? color : context.colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: context.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statusLine(bool isDone) {
    return Container(
      alignment: Alignment.centerLeft,
      margin: const EdgeInsets.only(left: 10),
      width: 2,
      height: 24,
      color: isDone ? const Color(0xFFEA580C) : Theme.of(context).dividerColor,
    );
  }
}
