import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import '../../models/temple_booking_mock.dart';
import 'temple_details_screen.dart';

class TempleBookingDashboardScreen extends StatefulWidget {
  const TempleBookingDashboardScreen({super.key});

  @override
  State<TempleBookingDashboardScreen> createState() => _TempleBookingDashboardScreenState();
}

class _TempleBookingDashboardScreenState extends State<TempleBookingDashboardScreen> {
  final PageController _carouselController = PageController();
  Timer? _carouselTimer;
  int _carouselCurrentPage = 0;

  bool _isLoading = true;
  bool _hasError = false;
  bool _locationDisabled = false;

  // Selected carousel temples
  final List<TempleBookingMock> _featuredTemples = mockTemples.sublist(0, 5);

  @override
  void initState() {
    super.initState();
    _startSimulatedLoading();
    _startCarouselTimer();
  }

  @override
  void dispose() {
    _carouselTimer?.cancel();
    _carouselController.dispose();
    super.dispose();
  }

  void _startSimulatedLoading() {
    setState(() {
      _isLoading = true;
      _hasError = false;
      _locationDisabled = false;
    });
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    });
  }

  void _startCarouselTimer() {
    _carouselTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_carouselController.hasClients) {
        _carouselCurrentPage = (_carouselCurrentPage + 1) % _featuredTemples.length;
        _carouselController.animateToPage(
          _carouselCurrentPage,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  void _triggerError(String type) {
    setState(() {
      _isLoading = false;
      if (type == 'network') {
        _hasError = true;
      } else {
        _locationDisabled = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isTablet = screenWidth > 800;
    final int crossAxisCount = isTablet ? 3 : 2;
    final double childAspectRatio = isTablet ? 0.85 : 0.72;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Darshan Queue & Pilgrim Booking',
          style: GoogleFonts.poppins(
            color: const Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFFEA580C)),
            onPressed: _startSimulatedLoading,
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Color(0xFF0F172A)),
            onSelected: _triggerError,
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'network', child: Text('Simulate Network Error')),
              const PopupMenuItem(value: 'location', child: Text('Simulate Location Disabled')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          _startSimulatedLoading();
        },
        color: const Color(0xFFEA580C),
        child: _buildBody(crossAxisCount, childAspectRatio),
      ),
    );
  }

  Widget _buildBody(int crossAxisCount, double childAspectRatio) {
    if (_isLoading) {
      return _buildShimmerLoading();
    }
    if (_hasError) {
      return _buildErrorState('Unable to load temple queue information.\nPlease check your internet connection.');
    }
    if (_locationDisabled) {
      return _buildErrorState('Enable location access to find nearby temples.');
    }

    return CustomScrollView(
      slivers: [
        // Featured Carousel
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: _buildFeaturedCarousel(),
          ),
        ),

        // AI recommendation
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: _buildAiRecommendationCard(),
          ),
        ),

        // Section Title
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Popular Temples Near You',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                Text(
                  'See all',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFEA580C),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Responsive Grid List
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: childAspectRatio,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final temple = mockTemples[index];
                return TempleGridCard(temple: temple)
                    .animate(delay: (100 * index).ms)
                    .fade(duration: 450.ms)
                    .slideY(begin: 0.1, end: 0);
              },
              childCount: mockTemples.length,
            ),
          ),
        ),
      ],
    );
  }

  // ── Featured Temple Carousel ───────────────────────────────────────────────
  Widget _buildFeaturedCarousel() {
    return Column(
      children: [
        SizedBox(
          height: 240,
          child: PageView.builder(
            controller: _carouselController,
            onPageChanged: (index) {
              _carouselCurrentPage = index;
            },
            itemCount: _featuredTemples.length,
            itemBuilder: (context, index) {
              final t = _featuredTemples[index];
              return GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => TempleDetailsScreen(temple: t),
                )),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 16, offset: const Offset(0, 8)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Image
                        CachedNetworkImage(
                          imageUrl: t.imageUrl,
                          fit: BoxFit.cover,
                        ),
                        // Dark overlay
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.black.withOpacity(0.2), Colors.black.withOpacity(0.7)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                        // Content overlay
                        Positioned(
                          top: 16,
                          left: 16,
                          right: 16,
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF22C55E),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text('🟢 OPEN NOW',
                                    style: GoogleFonts.poppins(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF8B5CF6),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text('👑 VIP AVAILABLE',
                                    style: GoogleFonts.poppins(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),
                        Positioned(
                          bottom: 16,
                          left: 18,
                          right: 18,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.name,
                                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                              Text('Special Darshan Available Today',
                                  style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500)),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Icon(Icons.location_on, color: Colors.white70, size: 13),
                                  const SizedBox(width: 4),
                                  Text(t.location, style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11)),
                                  const Spacer(),
                                  const Icon(Icons.access_time, color: Colors.white70, size: 13),
                                  const SizedBox(width: 4),
                                  Text('Avg Wait: ${t.waitTime}', style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: Colors.white24,
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Center(
                                        child: Text('View Queue', style: GoogleFonts.poppins(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Container(
                                      height: 36,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFEA580C)]),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Center(
                                        child: Text('Book Darshan', style: GoogleFonts.poppins(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        SmoothPageIndicator(
          controller: _carouselController,
          count: _featuredTemples.length,
          effect: const ExpandingDotsEffect(
            activeDotColor: Color(0xFFEA580C),
            dotColor: Color(0xFFE2E8F0),
            dotHeight: 6,
            dotWidth: 6,
            expansionFactor: 4,
            spacing: 6,
          ),
        ),
      ],
    );
  }

  // ── AI Temple Recommendation Card ──────────────────────────────────────────
  Widget _buildAiRecommendationCard() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEA580C).withOpacity(0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              color: Colors.white24,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🙏 AI Temple Recommendation',
                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Best time to visit Tirumala tomorrow:\n5:00 AM – 7:00 AM',
                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600, height: 1.4),
                ),
                const SizedBox(height: 4),
                Text(
                  'Expected crowd is LOW. Free Darshan waiting time may be under 15 minutes.',
                  style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Shimmer Loading State ──────────────────────────────────────────────────
  Widget _buildShimmerLoading() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          height: 240,
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(28),
          ),
        ),
        const SizedBox(height: 20),
        Container(
          height: 100,
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(28),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(width: 150, height: 20, color: Colors.grey.shade200),
            Container(width: 50, height: 20, color: Colors.grey.shade200),
          ],
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          childAspectRatio: 0.55,
          children: List.generate(4, (index) => Container(
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(24),
            ),
          )),
        ),
      ],
    ).animate(onPlay: (controller) => controller.repeat(reverse: true)).fade(begin: 0.5, end: 0.8, duration: 800.ms);
  }

  // ── Error State / Location Disabled ────────────────────────────────────────
  Widget _buildErrorState(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 64, color: Color(0xFF94A3B8)),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 15, color: const Color(0xFF475569), fontWeight: FontWeight.w600, height: 1.5),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _startSimulatedLoading,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEA580C),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: const Text('Retry', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Premium Temple Card Widget ───────────────────────────────────────────────
class TempleGridCard extends StatefulWidget {
  final TempleBookingMock temple;
  const TempleGridCard({super.key, required this.temple});

  @override
  State<TempleGridCard> createState() => _TempleGridCardState();
}

class _TempleGridCardState extends State<TempleGridCard> {
  bool _isHovered = false;

  Color _getBadgeColor(String status) {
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
        return const Color(0xFF22C55E);
    }
  }

  Color _getCrowdBarColor(String level) {
    if (level.toLowerCase() == 'low') return const Color(0xFF22C55E);
    if (level.toLowerCase() == 'medium' || level.toLowerCase() == 'moderate') return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  Widget _buildLiveQueueBadge(String qStatus) {
    Color badgeColor = const Color(0xFF22C55E);
    if (qStatus.contains('Moderate')) badgeColor = const Color(0xFFF59E0B);
    if (qStatus.contains('Heavy')) badgeColor = const Color(0xFFEF4444);
    if (qStatus.contains('VIP')) badgeColor = const Color(0xFF2563EB);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: badgeColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: badgeColor.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6, height: 6,
            decoration: BoxDecoration(color: badgeColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(qStatus, style: TextStyle(color: badgeColor, fontSize: 9, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildCrowdMeter(String level) {
    int activeBars = 1;
    if (level.toLowerCase() == 'medium') activeBars = 3;
    if (level.toLowerCase() == 'high') activeBars = 5;
    Color color = _getCrowdBarColor(level);

    return Row(
      children: List.generate(5, (index) {
        final isActive = index < activeBars;
        return Expanded(
          child: Container(
            margin: const EdgeInsets.only(right: 3),
            height: 5,
            decoration: BoxDecoration(
              color: isActive ? color : const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final badgeColor = _getBadgeColor(widget.temple.status);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => TempleDetailsScreen(temple: widget.temple),
        )),
        child: AnimatedScale(
          scale: _isHovered ? 1.02 : 1.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Temple Image with open status badge overlay
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(23)),
                      child: CachedNetworkImage(
                        imageUrl: widget.temple.imageUrl,
                        height: 180,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: badgeColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          widget.temple.status,
                          style: GoogleFonts.poppins(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),

                // Temple details body
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Name & location
                        Text(
                          widget.temple.name,
                          style: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(Icons.location_on, size: 10, color: Color(0xFF94A3B8)),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                widget.temple.location,
                                style: GoogleFonts.poppins(fontSize: 10.5, color: const Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Live status / wait time row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildLiveQueueBadge(widget.temple.queueStatus),
                            Text('⏱ ${widget.temple.waitTime}',
                                style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF475569))),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Crowd Level Meter
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Crowd Level', style: GoogleFonts.poppins(fontSize: 10, color: const Color(0xFF94A3B8), fontWeight: FontWeight.w600)),
                            Text(widget.temple.crowdLevel, style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.bold, color: _getCrowdBarColor(widget.temple.crowdLevel))),
                          ],
                        ),
                        const SizedBox(height: 4),
                        _buildCrowdMeter(widget.temple.crowdLevel),
                        const SizedBox(height: 8),

                        // Best Time today
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFEF3C7)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.star, color: Color(0xFFF59E0B), size: 11),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Best Time: ${widget.temple.bestTime}',
                                        style: GoogleFonts.poppins(fontSize: 9, color: const Color(0xFFB45309), fontWeight: FontWeight.bold)),
                                    Text('Low crowd expected',
                                        style: GoogleFonts.poppins(fontSize: 8, color: const Color(0xFFD97706))),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),

                        // Best Day this week
                        Row(
                          children: [
                            const Icon(Icons.calendar_month, color: Color(0xFFEA580C), size: 12),
                            const SizedBox(width: 4),
                            Text('Best Day: ${widget.temple.bestDay}',
                                style: GoogleFonts.poppins(fontSize: 9, color: const Color(0xFF475569), fontWeight: FontWeight.w600)),
                          ],
                        ),
                        const Spacer(),

                        // Darshan pricing & Availability info
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('🎫 Free Darshan: Today Available',
                                  style: GoogleFonts.poppins(fontSize: 8.5, color: const Color(0xFF22C55E), fontWeight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text('💰 Special Entry: ${widget.temple.specialEntryPrice} (Next: ${widget.temple.nextSlot})',
                                  style: GoogleFonts.poppins(fontSize: 8.5, color: const Color(0xFF2563EB), fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
