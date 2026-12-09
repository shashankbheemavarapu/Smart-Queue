import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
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
  State<DiningQueueConfirmationScreen> createState() => _DiningQueueConfirmationScreenState();
}

class _DiningQueueConfirmationScreenState extends State<DiningQueueConfirmationScreen> {
  bool _isConfirmed = false;
  bool _isProcessing = false;

  // Live status state variables
  int _liveQueuePosition = 12;
  String _kitchenStatus = 'Received'; // Received, Preparing, Almost Ready, Ready to Serve
  int _estimatedReadyMinutes = 15;
  String _tableAssignment = 'Pending';
  Timer? _simulationTimer;

  @override
  void dispose() {
    _simulationTimer?.cancel();
    super.dispose();
  }

  void _confirmPreOrder() {
    setState(() => _isProcessing = true);
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _isConfirmed = true;
          _liveQueuePosition = 12;
          _kitchenStatus = 'Received';
          _estimatedReadyMinutes = 15;
          _tableAssignment = 'Pending';
        });
        _startLiveSimulation();
      }
    });
  }

  void _startLiveSimulation() {
    // Simulate progression of queue position and kitchen status
    int ticks = 0;
    _simulationTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      ticks++;
      setState(() {
        if (ticks == 1) {
          _liveQueuePosition = 8;
          _kitchenStatus = 'Received';
          _estimatedReadyMinutes = 14;
        } else if (ticks == 2) {
          _liveQueuePosition = 5; // Reaches threshold!
          _kitchenStatus = 'Preparing';
          _estimatedReadyMinutes = 10;
        } else if (ticks == 3) {
          _liveQueuePosition = 3;
          _kitchenStatus = 'Almost Ready';
          _estimatedReadyMinutes = 5;
          _tableAssignment = 'T-14';
        } else if (ticks == 4) {
          _liveQueuePosition = 1;
          _kitchenStatus = 'Ready to Serve';
          _estimatedReadyMinutes = 0;
          _tableAssignment = 'T-14';
          timer.cancel();
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _isConfirmed ? 'Live Food Status' : 'Smart Dining Confirmation',
          style: GoogleFonts.poppins(color: const Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: _isConfirmed ? _buildLiveStatusTracking() : _buildConfirmationPanel(),
      ),
    );
  }

  // ── CONFIRMATION PANEL (State 1) ──────────────────────────────────────────
  Widget _buildConfirmationPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Card summary
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 8)),
            ],
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.restaurant.name,
                style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
              ),
              const SizedBox(height: 12),
              _confirmRow('Queue Position', '#12'),
              const Divider(height: 24),
              _confirmRow('Estimated Table Time', '${widget.restaurant.waitTimeMinutes} min'),
              const Divider(height: 24),
              _confirmRow('Food Preparation Time', '15 min'),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Sync Timing Warning Box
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
                      'Queue & Kitchen Sync Active',
                      style: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.bold, color: const Color(0xFFC2410C)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '⚡ Your food will start preparing when your queue position reaches #5.',
                      style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFFEA580C), height: 1.4, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Order Summary Checklist
        Text(
          'Order Summary',
          style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              ...widget.cartItems.map((c) {
                final RestaurantMenuItem item = c['item'];
                final int qty = c['qty'];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${item.name} ×$qty', style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF475569))),
                      Text('₹${(item.price * qty).toInt()}', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF334155))),
                    ],
                  ),
                );
              }),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total Cost', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF1E293B))),
                  Text('₹${widget.totalPrice.toInt()}', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFFEA580C))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),

        // Confirm button
        SizedBox(
          width: double.infinity,
          height: 50,
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(25),
              boxShadow: [
                BoxShadow(color: const Color(0xFFEA580C).withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4)),
              ],
            ),
            child: ElevatedButton(
              onPressed: _isProcessing ? null : _confirmPreOrder,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
              ),
              child: _isProcessing
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : Text('Confirm Pre-Order', style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white)),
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
        Text(label, style: GoogleFonts.poppins(fontSize: 13.5, color: const Color(0xFF64748B), fontWeight: FontWeight.w500)),
        Text(val, style: GoogleFonts.poppins(fontSize: 14.5, fontWeight: FontWeight.bold, color: const Color(0xFF1E293B))),
      ],
    );
  }

  // ── LIVE KITCHEN & QUEUE TRACKING PANEL (State 2) ─────────────────────────
  Widget _buildLiveStatusTracking() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Live Stat card
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 8)),
            ],
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _statCol('Queue Position', '#$_liveQueuePosition', const Color(0xFFEA580C)),
                  Container(width: 1, height: 40, color: const Color(0xFFE2E8F0)),
                  _statCol('Estimated Ready', '$_estimatedReadyMinutes min', const Color(0xFFF59E0B)),
                  Container(width: 1, height: 40, color: const Color(0xFFE2E8F0)),
                  _statCol('Table', _tableAssignment, const Color(0xFF22C55E)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Live Food Status preparation path
        Text(
          '🍽 Live Food Status',
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            children: [
              _statusStep('Received', 'Kitchen has received your pre-order details', _kitchenStatus == 'Received', const Color(0xFFF59E0B)),
              _statusLine(_kitchenStatus != 'Received'),
              _statusStep('Preparing', 'Chef is cooking your selected food dishes', _kitchenStatus == 'Preparing', const Color(0xFFF97316)),
              _statusLine(_kitchenStatus == 'Almost Ready' || _kitchenStatus == 'Ready to Serve'),
              _statusStep('Almost Ready', 'Food is being plated and garnished', _kitchenStatus == 'Almost Ready', const Color(0xFF2563EB)),
              _statusLine(_kitchenStatus == 'Ready to Serve'),
              _statusStep('Ready to Serve', 'Your fresh hot food is served at table $_tableAssignment', _kitchenStatus == 'Ready to Serve', const Color(0xFF22C55E)),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Done button to navigate to Wallet
        SizedBox(
          width: double.infinity,
          height: 50,
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(25),
              boxShadow: [
                BoxShadow(color: const Color(0xFFEA580C).withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4)),
              ],
            ),
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(context); // pop confirmation
                Navigator.pop(context); // pop menu screen
                Navigator.pop(context); // pop details screen
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const DigitalSmartTokenWalletScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
              ),
              child: Text(_kitchenStatus == 'Ready to Serve' ? 'Track In Wallet' : 'Track In Wallet', style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statCol(String label, String val, Color color) {
    return Column(
      children: [
        Text(label, style: GoogleFonts.poppins(fontSize: 10.5, color: const Color(0xFF94A3B8), fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(val, style: GoogleFonts.poppins(fontSize: 16.5, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }

  Widget _statusStep(String title, String desc, bool isActive, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22, height: 22,
          decoration: BoxDecoration(
            color: isActive ? color : const Color(0xFFE2E8F0),
            shape: BoxShape.circle,
            border: Border.all(color: isActive ? color.withOpacity(0.3) : Colors.transparent, width: 4),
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
                  color: isActive ? color : const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF94A3B8)),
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
      width: 2, height: 24,
      color: isDone ? const Color(0xFFEA580C) : const Color(0xFFE2E8F0),
    );
  }
}
