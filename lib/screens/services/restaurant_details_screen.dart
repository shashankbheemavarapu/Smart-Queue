import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../models/nearby_place.dart';
import '../../models/restaurant_mock.dart';
import '../../repositories/booking_repository.dart';
import '../../repositories/queue_repository.dart';
import '../../services/api_service.dart';
import '../../theme/app_colors.dart';
import 'restaurant_menu_screen.dart';

class RestaurantDetailsScreen extends StatefulWidget {
  final RestaurantMock restaurant;
  const RestaurantDetailsScreen({super.key, required this.restaurant});

  @override
  State<RestaurantDetailsScreen> createState() =>
      _RestaurantDetailsScreenState();
}

class _SmartDiningConfirmDialog extends StatelessWidget {
  final RestaurantMock restaurant;
  final String? tokenNumber;
  const _SmartDiningConfirmDialog({required this.restaurant, this.tokenNumber});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      backgroundColor: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Checked circle icon
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFBFDBFE), width: 1.5),
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF2563EB),
                size: 36,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              tokenNumber != null
                  ? 'Queue Joined ($tokenNumber)'
                  : 'Queue Joined Successfully',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Estimated waiting time: ${restaurant.waitTimeMinutes} min',
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: const Color(0xFF475569),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Would you like to pre-order your food while waiting?',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: const Color(0xFF64748B),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Cancel',
                      style: GoogleFonts.poppins(
                        color: const Color(0xFF94A3B8),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context); // pop dialog
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                RestaurantMenuScreen(restaurant: restaurant),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      child: Text(
                        'Browse Menu',
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RestaurantDetailsScreenState extends State<RestaurantDetailsScreen> {
  bool _isBookmarked = false;
  bool _isJoining = false;
  bool _isReserving = false;
  String _selectedTableType = '2-Seater';
  int _partySize = 2;
  String _selectedTimeSlot = 'Next Available';

  static const List<String> _tableOptions = [
    '2-Seater',
    '4-Seater',
    'Family Table',
    'Party Hall',
  ];

  static const List<String> _slotOptions = [
    'Next Available',
    '12:30 PM',
    '01:30 PM',
    '07:30 PM',
    '08:30 PM',
    '09:30 PM',
  ];

  @override
  void initState() {
    super.initState();
    _loadBookmarkState();
  }

  NearbyPlace get _asNearbyPlace => NearbyPlace(
    placeId: widget.restaurant.id,
    name: widget.restaurant.name,
    address: widget.restaurant.location,
    latitude: 0,
    longitude: 0,
    rating: widget.restaurant.rating,
    userRatingsTotal: 0,
    openNow: true,
    category: 'Restaurant',
    imageUrl: widget.restaurant.imageUrl.isEmpty
        ? null
        : widget.restaurant.imageUrl,
    avgWaitMinutes: widget.restaurant.waitTimeMinutes,
  );

  Future<void> _loadBookmarkState() async {
    if (Firebase.apps.isEmpty) return;
    try {
      final saved = await ApiService.getSavedServices();
      if (!mounted) return;
      final isSaved = saved.any(
        (item) => item['placeId'] == widget.restaurant.id,
      );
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
            nextVal
                ? 'Restaurant saved to favourites.'
                : 'Removed from favourites.',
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

  Future<void> _joinQueueFlow() async {
    setState(() => _isJoining = true);
    try {
      final token = await QueueRepository().joinQueue(
        widget.restaurant.id,
        placeName: widget.restaurant.name,
        category: 'Restaurant',
        queueType: 'Smart Dining Waitlist',
      );
      if (!mounted) return;
      setState(() => _isJoining = false);
      showDialog(
        context: context,
        builder: (_) => _SmartDiningConfirmDialog(
          restaurant: widget.restaurant,
          tokenNumber: token.tokenNumber,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isJoining = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not join dining queue: $e'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  Future<void> _reserveTable() async {
    setState(() => _isReserving = true);
    try {
      final booking = await BookingRepository().createBooking(
        placeId: widget.restaurant.id,
        placeName: widget.restaurant.name,
        bookingType: 'restaurant_table',
        tierOrTable: _selectedTableType,
        bookingDate: DateTime.now(),
        timeSlot: _selectedTimeSlot,
        partySize: _partySize,
      );
      if (!mounted) return;
      setState(() => _isReserving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Table reserved (${booking.tokenNumber}) at ${widget.restaurant.name}!',
          ),
          backgroundColor: const Color(0xFF22C55E),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isReserving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reservation failed: $e'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  Color _getBadgeColor(String qStatus) {
    if (qStatus.contains('Available') || qStatus.contains('Low'))
      return const Color(0xFF22C55E);
    if (qStatus.contains('Moderate') || qStatus.contains('Recommended'))
      return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _getBadgeColor(widget.restaurant.queueStatus);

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
            widget.restaurant.name,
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
                    ? const Color(0xFFF97316)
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
                          _buildChefSpecialsList(),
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
                        _buildTableAvailabilityPanel(),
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
              // Hero header image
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
                    child: const Icon(
                      Icons.arrow_back,
                      color: Color(0xFF0F172A),
                      size: 20,
                    ),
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
                          _isBookmarked
                              ? Icons.bookmark
                              : Icons.bookmark_border,
                          color: _isBookmarked
                              ? const Color(0xFFF97316)
                              : const Color(0xFF0F172A),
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
                      // Table Availability Panel
                      _buildTableAvailabilityPanel(),
                      const SizedBox(height: 24),

                      // Chef Specials menu highlights
                      _buildChefSpecialsList(),
                      const SizedBox(height: 24),

                      // Crowd Analytics Forecast
                      _buildCrowdForecast(),
                      const SizedBox(height: 24),

                      // Restaurant Timings
                      _buildTimings(),
                      const SizedBox(height: 24),

                      // Facilities list
                      _buildFacilities(),
                      const SizedBox(
                        height: 100,
                      ), // padding for sticky bottom bar
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Sticky Bottom Actions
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
        widget.restaurant.imageUrl.startsWith('http')
            ? CachedNetworkImage(
                imageUrl: widget.restaurant.imageUrl,
                fit: BoxFit.cover,
                errorWidget: (context, url, error) => Container(
                  color: context.colors.iceBlue,
                  child: Center(
                    child: Icon(
                      Icons.restaurant_rounded,
                      size: 56,
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
              )
            : Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFF97316), Color(0xFF9A3412)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: const Center(
                  child: Icon(
                    Icons.restaurant_rounded,
                    size: 60,
                    color: Colors.white54,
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      widget.restaurant.status,
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star,
                          color: Color(0xFFF59E0B),
                          size: 12,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${widget.restaurant.rating}',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.restaurant.name,
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.location_on,
                    color: Colors.white70,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      widget.restaurant.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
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

  // ── Table Availability Glassmorphism Card ──────────────────────────────────
  Widget _buildTableAvailabilityPanel() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.restaurant, color: Color(0xFFF97316), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Table Selection & Reference Status',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: context.colors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF97316).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Reference Guide',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFEA580C),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Choose Table & Party Size',
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _tableOptions.map((tbl) {
              final selected = _selectedTableType == tbl;
              return ChoiceChip(
                label: Text(tbl),
                selected: selected,
                selectedColor: const Color(0xFFEA580C),
                labelStyle: TextStyle(
                  color: selected ? Colors.white : context.colors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _selectedTableType = tbl),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              Text(
                'Party Size:',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.colors.textPrimary,
                ),
              ),
              IconButton(
                onPressed: _partySize > 1
                    ? () => setState(() => _partySize--)
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                '$_partySize',
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: context.colors.textPrimary,
                ),
              ),
              IconButton(
                onPressed: _partySize < 12
                    ? () => setState(() => _partySize++)
                    : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _slotOptions.map((slot) {
              final selected = _selectedTimeSlot == slot;
              return ChoiceChip(
                label: Text(slot),
                selected: selected,
                selectedColor: const Color(0xFFEA580C),
                labelStyle: TextStyle(
                  color: selected ? Colors.white : context.colors.textPrimary,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _selectedTimeSlot = slot),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          _tableRow(
            '🍽 2-Seater Table',
            widget.restaurant.twoSeaterStatus,
            const Color(0xFF22C55E),
          ),
          const Divider(height: 24),
          _tableRow(
            '🍽 4-Seater Table',
            widget.restaurant.fourSeaterStatus,
            widget.restaurant.fourSeaterStatus.contains('wait')
                ? const Color(0xFFF59E0B)
                : const Color(0xFF22C55E),
          ),
          const Divider(height: 24),
          _tableRow(
            '🍽 Family Table',
            widget.restaurant.familyTableStatus,
            widget.restaurant.familyTableStatus.contains('wait')
                ? const Color(0xFFF59E0B)
                : const Color(0xFF22C55E),
          ),
          const Divider(height: 24),
          _tableRow(
            '🎉 Party Hall',
            widget.restaurant.partyHallStatus,
            const Color(0xFF2563EB),
          ),
        ],
      ),
    );
  }

  Widget _tableRow(String label, String status, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: context.colors.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Chef Specials horizontal highlights list ────────────────────────────────
  Widget _buildChefSpecialsList() {
    final specials = widget.restaurant.chefSpecials;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                '🔥 Chef Specials',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: context.colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      RestaurantMenuScreen(restaurant: widget.restaurant),
                ),
              ),
              child: Text(
                'View Menu',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: const Color(0xFFF97316),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 160,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: specials.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = specials[index];
              return Container(
                width: 140,
                decoration: BoxDecoration(
                  color: context.colors.cardBackground,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(17),
                      ),
                      child: CachedNetworkImage(
                        imageUrl: item.imageUrl,
                        height: 85,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorWidget: (context, url, error) => Container(
                          height: 85,
                          width: double.infinity,
                          color: context.colors.iceBlue,
                          child: Icon(
                            Icons.fastfood_rounded,
                            color: context.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: context.colors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const Spacer(),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '₹${item.price.toInt()}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFFF97316),
                                  ),
                                ),
                                const Icon(
                                  Icons.add_circle,
                                  color: Color(0xFFEA580C),
                                  size: 18,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ── Crowd Forecast Analytics Forecast ─────────────────────────────────────
  Widget _buildCrowdForecast() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart, color: Color(0xFFF97316), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Crowd Forecast',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: context.colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _forecastRow('Lunch Time', widget.restaurant.forecastLunch),
          const SizedBox(height: 14),
          _forecastRow('Evening Rush', widget.restaurant.forecastEvening),
          const SizedBox(height: 14),
          _forecastRow('Dinner Peak', widget.restaurant.forecastDinner),
          const SizedBox(height: 14),
          _forecastRow('Late Night', widget.restaurant.forecastLateNight),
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
              child: Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${(value * 100).toInt()}% crowd',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: context.colors.textSecondary,
              ),
            ),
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
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.access_time_filled,
                color: Color(0xFFEA580C),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Restaurant Timings',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: context.colors.textPrimary,
                  ),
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
              _timingCol('🕓 Opening', widget.restaurant.openingTime),
              _timingCol(
                '🍴 Lunch',
                widget.restaurant.lunchTimings.split('–')[0],
              ),
              _timingCol(
                '🌙 Dinner',
                widget.restaurant.dinnerTimings.split('–')[0],
              ),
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
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 11,
            color: context.colors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          time,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: context.colors.textPrimary,
          ),
        ),
      ],
    );
  }

  // ── Facilities Chips ───────────────────────────────────────────────────────
  Widget _buildFacilities() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Facilities Available',
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: context.colors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: widget.restaurant.facilities.map((fac) {
            IconData icon = Icons.check_circle_outline;
            if (fac.contains('Parking')) icon = Icons.local_parking;
            if (fac.contains('Annadanam') || fac.contains('Buffet'))
              icon = Icons.restaurant;
            if (fac.contains('WiFi')) icon = Icons.wifi;
            if (fac.contains('AC')) icon = Icons.ac_unit;
            if (fac.contains('Hall')) icon = Icons.meeting_room;
            if (fac.contains('Wheelchair')) icon = Icons.accessible;
            if (fac.contains('UPI')) icon = Icons.payment;
            if (fac.contains('Friendly')) icon = Icons.child_care;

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
                  Text(
                    fac,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: context.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ── Sticky Bottom Action Bar ───────────────────────────────────────────────
  Widget _buildStickyBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Row(
        children: [
          // Join Queue
          Expanded(
            child: SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: _isJoining ? null : _joinQueueFlow,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFEA580C),
                  side: const BorderSide(color: Color(0xFFEA580C), width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: _isJoining
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Color(0xFFEA580C),
                          strokeWidth: 2,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.people_outline, size: 18),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Join Queue',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Reserve Table
          Expanded(
            child: SizedBox(
              height: 48,
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFEA580C).withOpacity(0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: _isReserving ? null : _reserveTable,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: _isReserving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.calendar_month,
                              color: Colors.white,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Reserve Table',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Directions map pin
          Container(
            height: 48,
            width: 48,
            decoration: BoxDecoration(
              color: context.colors.background,
              borderRadius: BorderRadius.circular(24),
            ),
            child: IconButton(
              icon: Icon(Icons.directions, color: context.colors.textSecondary),
              onPressed: () => launchUrl(
                Uri.parse(
                  'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('${widget.restaurant.name} ${widget.restaurant.location}')}',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
