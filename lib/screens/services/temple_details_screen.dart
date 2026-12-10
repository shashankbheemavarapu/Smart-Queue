import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../models/nearby_place.dart';
import '../../models/queue_token_model.dart';
import '../../models/temple_booking_mock.dart';
import '../../repositories/booking_repository.dart';
import '../../repositories/queue_repository.dart';
import '../../services/api_service.dart';
import '../../theme/app_colors.dart';
import '../tracking/live_queue_tracking_screen.dart';
import 'digital_smart_token_wallet_screen.dart';

class TempleDetailsScreen extends StatefulWidget {
  final TempleBookingMock temple;
  const TempleDetailsScreen({super.key, required this.temple});

  @override
  State<TempleDetailsScreen> createState() => _TempleDetailsScreenState();
}

class _TempleDetailsScreenState extends State<TempleDetailsScreen> with TickerProviderStateMixin {
  bool _isBookmarked = false;
  bool _isBooking = false;
  int _selectedDateIndex = 1; // Tue
  int _selectedTimeIndex = 2; // 11:00 AM

  late List<DateTime> _dates;
  final List<String> _timeSlots = ['6:00 AM', '9:30 AM', '11:00 AM', '2:00 PM', '4:30 PM', '6:30 PM'];

  final QueueRepository _queueRepo = QueueRepository();

  @override
  void initState() {
    super.initState();
    // 5 days starting from today
    final now = DateTime.now();
    _dates = List.generate(5, (i) => now.add(Duration(days: i)));
    _loadBookmarkState();
  }

  NearbyPlace get _asNearbyPlace => NearbyPlace(
        placeId: widget.temple.id,
        name: widget.temple.name,
        address: widget.temple.location,
        latitude: 0,
        longitude: 0,
        rating: widget.temple.rating,
        userRatingsTotal: 0,
        openNow: true,
        category: 'Temple',
        imageUrl: widget.temple.imageUrl,
        avgWaitMinutes: 15,
      );

  Future<void> _loadBookmarkState() async {
    if (Firebase.apps.isEmpty) return;
    try {
      final saved = await ApiService.getSavedServices();
      if (!mounted) return;
      final isSaved =
          saved.any((item) => item['placeId'] == widget.temple.id);
      setState(() => _isBookmarked = isSaved);
    } catch (_) {}
  }

  Future<void> _toggleBookmark() async {
    final nextVal = !_isBookmarked;
    setState(() => _isBookmarked = nextVal);
    try {
      await ApiService.toggleSavedPlace(_asNearbyPlace, save: nextVal);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextVal ? 'Temple saved to favourites.' : 'Removed from favourites.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBookmarked = !nextVal);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update favourite: $e'),
          backgroundColor: context.colors.error,
        ),
      );
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'OPEN NOW':
        return const Color(0xFF22C55E);
      case 'LIMITED SLOTS':
        return const Color(0xFFF59E0B);
      case 'FULLY BOOKED':
        return const Color(0xFFEF4444);
      case 'SPECIAL DARSHAN':
        return const Color(0xFF7C3AED);
      case 'VIP AVAILABLE':
        return const Color(0xFF2563EB);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  Future<void> _bookDarshan() async {
    if (_isBooking) return;
    setState(() => _isBooking = true);
    try {
      final parsedAmount = double.tryParse(
            widget.temple.specialEntryPrice.replaceAll(RegExp(r'[^0-9.]'), ''),
          ) ??
          0.0;
      final booking = await BookingRepository().createBooking(
        placeId: widget.temple.id,
        placeName: widget.temple.name,
        bookingType: 'temple_darshan',
        tierOrTable: 'Special Darshan',
        bookingDate: _dates[_selectedDateIndex],
        timeSlot: _timeSlots[_selectedTimeIndex],
        amount: parsedAmount,
      );
      if (!mounted) return;
      setState(() => _isBooking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Darshan confirmed (${booking.tokenNumber}) for ${_timeSlots[_selectedTimeIndex]}!',
          ),
          backgroundColor: const Color(0xFF22C55E),
        ),
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const DigitalSmartTokenWalletScreen(),
        ),
      );
    } catch (e, st) {
      debugPrint('TempleDetailsScreen._bookDarshan error: $e\n$st');
      if (!mounted) return;
      setState(() => _isBooking = false);
      final message = e is BookingException
          ? e.message
          : BookingRepository.friendlyErrorMessage(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _getStatusColor(widget.temple.status);

    if (context.isDesktop) {
      return Scaffold(
        backgroundColor: context.colors.background,
        appBar: AppBar(
          backgroundColor: context.colors.cardBackground,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: context.colors.textPrimary),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            widget.temple.name,
            style: GoogleFonts.poppins(
              color: context.colors.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          actions: [
            IconButton(
              icon: Icon(
                _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                color: _isBookmarked
                    ? const Color(0xFFEA580C)
                    : context.colors.textPrimary,
              ),
              onPressed: _toggleBookmark,
            ),
          ],
        ),
        body: ResponsiveCenter(
          maxWidth: 1200,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 6,
                  child: DesktopScrollbar(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(right: 12, bottom: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 360),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: _buildHeroMedia(statusColor),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          _buildDarshanPanel(),
                          const SizedBox(height: 24),
                          _buildCrowdForecast(),
                          const SizedBox(height: 24),
                          _buildTimings(),
                          const SizedBox(height: 24),
                          _buildFacilities(),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 4,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        _buildBookingCard(),
                        const SizedBox(height: 16),
                        _buildStickyBottomBar(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.background,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // Hero AppBar
              SliverAppBar(
                expandedHeight: 280,
                pinned: true,
                backgroundColor: const Color(0xFFEA580C),
                elevation: 0,
                leading: GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.arrow_back, color: Color(0xFF0F172A), size: 20),
                  ),
                ),
                actions: [
                  GestureDetector(
                    onTap: _toggleBookmark,
                    child: Container(
                      margin: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Icon(
                          _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                          color: _isBookmarked ? const Color(0xFFEA580C) : const Color(0xFF0F172A),
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: _buildHeroMedia(statusColor),
                ),
              ),

              // Content Body
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Today's Darshan panel
                      _buildDarshanPanel(),
                      const SizedBox(height: 24),

                      // Crowd Forecast Analytics
                      _buildCrowdForecast(),
                      const SizedBox(height: 24),

                      // Timings Section
                      _buildTimings(),
                      const SizedBox(height: 24),

                      // Booking Picker card
                      _buildBookingCard(),
                      const SizedBox(height: 24),

                      // Facilities Section
                      _buildFacilities(),
                      const SizedBox(height: 100), // padding for sticky bottom bar
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Sticky Bottom Bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildStickyBottomBar(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroMedia(Color statusColor) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.temple.imageUrl.startsWith('http')
            ? CachedNetworkImage(
                imageUrl: widget.temple.imageUrl,
                fit: BoxFit.cover,
                errorWidget: (context, url, error) => Container(
                  color: context.colors.iceBlue,
                  child: Center(
                    child: Icon(
                      Icons.temple_hindu_rounded,
                      size: 56,
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
              )
            : Image.asset(
                widget.temple.imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: context.colors.iceBlue,
                  child: Center(
                    child: Icon(
                      Icons.temple_hindu_rounded,
                      size: 56,
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
              ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.black.withOpacity(0.4),
                Colors.transparent,
                Colors.black.withOpacity(0.65),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
        Positioned(
          bottom: 24,
          left: 20,
          right: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      widget.temple.status,
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.circle, color: Color(0xFF22C55E), size: 8),
                        const SizedBox(width: 4),
                        Text(
                          'Wait: ${widget.temple.waitTime}',
                          style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.temple.name,
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.location_on, color: Colors.white70, size: 14),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      widget.temple.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Today's Darshan Panel (Glassmorphism design style) ──────────────────────
  Widget _buildDarshanPanel() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 8)),
        ],
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.star_outline, color: Color(0xFFEA580C), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Today\'s Darshan',
                  style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: context.colors.textPrimary),
                ),
              ),
              if (widget.temple.isReferenceSchedule)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Reference Guide',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          StreamBuilder<QueueDocumentModel?>(
            stream: Firebase.apps.isEmpty
                ? Stream.value(null)
                : _queueRepo.watchQueue(widget.temple.id),
            builder: (context, qSnap) {
              final queue = qSnap.data;
              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEA580C).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        queue == null
                            ? 'Live Queue: Starts on first booking'
                            : 'Live Serving ${queue.nowServingToken} • ${queue.waitingCount} waiting',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFEA580C),
                        ),
                      ),
                    ),
                    if (queue != null)
                      Text(
                        '~${queue.estimatedWaitingMinutes}m',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFFEA580C),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          _darshanRow('Free Darshan', widget.temple.freeDarshanWait, 'Free Entry', const Color(0xFF22C55E)),
          const Divider(height: 24),
          _darshanRow('Special Entry', widget.temple.specialEntryWait, widget.temple.specialEntryPrice, const Color(0xFFF59E0B)),
          const Divider(height: 24),
          _darshanRow('VIP Darshan', widget.temple.vipDarshanWait, widget.temple.vipDarshanPrice, const Color(0xFF2563EB)),
          const Divider(height: 24),
          _darshanRow('Seva Booking', 'Open', widget.temple.sevaAvailable ? 'Available' : 'Fully Booked', const Color(0xFF7C3AED)),
        ],
      ),
    );
  }

  Widget _darshanRow(String name, String time, String price, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: context.colors.textPrimary)),
              const SizedBox(height: 2),
              Text(price, style: GoogleFonts.poppins(fontSize: 11, color: context.colors.textSecondary)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            time,
            style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.bold, color: color),
          ),
        ),
      ],
    );
  }

  // ── Crowd Forecast Analytics ──────────────────────────────────────────────
  Widget _buildCrowdForecast() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 8)),
        ],
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart, color: Color(0xFFF59E0B), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Crowd Forecast',
                  style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: context.colors.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _forecastRow('Morning', widget.temple.forecastMorning),
          const SizedBox(height: 14),
          _forecastRow('Afternoon', widget.temple.forecastAfternoon),
          const SizedBox(height: 14),
          _forecastRow('Evening', widget.temple.forecastEvening),
          const SizedBox(height: 14),
          _forecastRow('Night', widget.temple.forecastNight),
        ],
      ),
    );
  }

  Widget _forecastRow(String label, double value) {
    Color barColor = const Color(0xFF22C55E);
    if (value > 0.5 && value <= 0.8) {
      barColor = const Color(0xFFF59E0B);
    } else if (value > 0.8) {
      barColor = const Color(0xFFEF4444);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(label, style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: context.colors.textPrimary)),
            ),
            const SizedBox(width: 8),
            Text('${(value * 100).toInt()}% crowd', style: GoogleFonts.poppins(fontSize: 12, color: context.colors.textSecondary)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: value,
            backgroundColor: Theme.of(context).dividerColor,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
            minHeight: 8,
          ),
        ),
      ],
    );
  }

  // ── Timings Section ────────────────────────────────────────────────────────
  Widget _buildTimings() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 8)),
        ],
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.access_time_filled, color: Color(0xFFEA580C), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Temple Timings',
                  style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: context.colors.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 16,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            children: [
              _timingCol('🌅 Opening', widget.temple.openingTime),
              _timingCol('✨ Suprabhatham', widget.temple.suprabhathamTime),
              _timingCol('🌙 Closing', widget.temple.closingTime),
            ],
          ),
        ],
      ),
    );
  }

  Widget _timingCol(String label, String time) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GoogleFonts.poppins(fontSize: 11, color: context.colors.textSecondary, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(time, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: context.colors.textPrimary)),
      ],
    );
  }

  // ── Facilities chips ───────────────────────────────────────────────────────
  Widget _buildFacilities() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Facilities Available',
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: context.colors.textPrimary),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: widget.temple.facilities.map((fac) {
            IconData icon = Icons.check_circle_outline;
            if (fac.contains('Parking')) icon = Icons.local_parking;
            if (fac.contains('Annadanam')) icon = Icons.restaurant;
            if (fac.contains('Accommodation')) icon = Icons.hotel;
            if (fac.contains('Bus')) icon = Icons.directions_bus;
            if (fac.contains('Wheelchair')) icon = Icons.accessible;
            if (fac.contains('WiFi')) icon = Icons.wifi;
            if (fac.contains('Water')) icon = Icons.local_drink;

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: context.colors.cardBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: const Color(0xFFEA580C), size: 14),
                  const SizedBox(width: 6),
                  Text(fac, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w500, color: context.colors.textSecondary)),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ── Booking Picker card ────────────────────────────────────────────────────
  Widget _buildBookingCard() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 8)),
        ],
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Select Date
          Text('Select Date',
              style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: context.colors.textSecondary)),
          const SizedBox(height: 10),
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _dates.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final d = _dates[i];
                final isSelected = i == _selectedDateIndex;
                const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
                final label = days[d.weekday - 1];
                return GestureDetector(
                  onTap: () => setState(() => _selectedDateIndex = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 54,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFFEA580C) : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? Colors.transparent : Theme.of(context).dividerColor),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(label,
                          style: TextStyle(
                            fontSize: 10,
                            color: isSelected ? Colors.white70 : context.colors.textSecondary)),
                        const SizedBox(height: 4),
                        Text('${d.day}',
                          style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold,
                            color: isSelected ? Colors.white : context.colors.textPrimary)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),

          // Select Time
          Text('Select Time',
              style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: context.colors.textSecondary)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: List.generate(_timeSlots.length, (i) {
              final isSelected = i == _selectedTimeIndex;
              return GestureDetector(
                onTap: () => setState(() => _selectedTimeIndex = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFFEA580C) : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isSelected ? Colors.transparent : Theme.of(context).dividerColor),
                  ),
                  child: Text(_timeSlots[i],
                    style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w500,
                      color: isSelected ? Colors.white : context.colors.textPrimary)),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  // ── Sticky Bottom Action Bar ───────────────────────────────────────────────
  Widget _buildStickyBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 16, offset: const Offset(0, -4)),
        ],
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LiveQueueTrackingScreen(
                        placeId: widget.temple.id,
                        placeName: widget.temple.name,
                      ),
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFEA580C),
                  side: const BorderSide(color: Color(0xFFEA580C), width: 1.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
                child: Text('View Queue', style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 13)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 48,
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
                    begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFFEA580C).withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4)),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: _isBooking ? null : _bookDarshan,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  child: _isBooking
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text('Book Darshan', style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            height: 48,
            width: 48,
            decoration: BoxDecoration(
              color: context.colors.background,
              borderRadius: BorderRadius.circular(24),
            ),
            child: IconButton(
              icon: Icon(Icons.directions, color: context.colors.textSecondary),
              onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('${widget.temple.name} ${widget.temple.location}')}')),
            ),
          ),
        ],
      ),
    );
  }
}
