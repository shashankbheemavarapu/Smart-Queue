import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import '../../models/restaurant_mock.dart';
import '../../services/osm_places_service.dart';
import 'restaurant_details_screen.dart';

class SmartDiningQueueScreen extends StatefulWidget {
  const SmartDiningQueueScreen({super.key});

  @override
  State<SmartDiningQueueScreen> createState() => _SmartDiningQueueScreenState();
}

class _SmartDiningQueueScreenState extends State<SmartDiningQueueScreen> {
  final PageController _carouselController = PageController();
  Timer? _carouselTimer;
  int _carouselCurrentPage = 0;

  bool _isLoading = true;
  bool _hasError = false;
  bool _locationDisabled = false;
  String? _errorMessage;

  final OsmPlacesService _placesService = OsmPlacesService();
  List<RestaurantMock> _restaurants = List<RestaurantMock>.from(mockRestaurants);
  List<RestaurantMock> get _featuredRestaurants =>
      _restaurants.take(6).toList();
  bool _usingDemoFallback = false;

  @override
  void initState() {
    super.initState();
    _startSimulatedLoading();
    _startCarouselTimer();
  }

  @override
  void dispose() {
    _placesService.dispose();
    _carouselTimer?.cancel();
    _carouselController.dispose();
    super.dispose();
  }

  Future<void> _startSimulatedLoading() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
      _locationDisabled = false;
      _usingDemoFallback = false;
    });
    try {
      final pos = await _placesService.getCurrentOrFallbackPosition();
      final places = await _placesService.getNearbyPlaces(
        position: pos,
        categoryType: 'Restaurant',
        radiusInMeters: 8000,
      );
      if (!mounted) return;
      if (places.isNotEmpty) {
        final mapped = places.take(12).toList().asMap().entries.map((entry) {
          final i = entry.key;
          final p = entry.value;
          final base = mockRestaurants[i % mockRestaurants.length];
          return RestaurantMock(
            id: p.placeId,
            name: p.name,
            cuisine: base.cuisine,
            location: p.address,
            distanceKm: p.distanceInKm,
            rating: p.rating,
            imageUrl: base.imageUrl,
            status: p.openNow ? 'OPEN NOW' : 'LIMITED SLOTS',
            queueStatus: p.openNow ? 'Tables Available' : 'Moderate Crowd',
            waitTimeMinutes: p.avgWaitMinutes,
            preOrderAvailable: base.preOrderAvailable,
            openingTime: base.openingTime,
            lunchTimings: base.lunchTimings,
            dinnerTimings: base.dinnerTimings,
            twoSeaterStatus: base.twoSeaterStatus,
            fourSeaterStatus: base.fourSeaterStatus,
            familyTableStatus: base.familyTableStatus,
            partyHallStatus: base.partyHallStatus,
            forecastLunch: base.forecastLunch,
            forecastEvening: base.forecastEvening,
            forecastDinner: base.forecastDinner,
            forecastLateNight: base.forecastLateNight,
            facilities: base.facilities,
            starters: base.starters,
            mainCourse: base.mainCourse,
            desserts: base.desserts,
            beverages: base.beverages,
          );
        }).toList();
        setState(() {
          _restaurants = mapped;
          _isLoading = false;
        });
        return;
      }
      setState(() {
        _hasError = true;
        _errorMessage = 'No nearby restaurants were returned for this area.';
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hasError = true;
        _errorMessage = e is OsmPlacesException
            ? e.message
            : 'Unable to load nearby restaurants. Check your internet connection.';
        _isLoading = false;
      });
    }
  }

  void _useDemoFallbackRestaurants() {
    setState(() {
      _hasError = false;
      _locationDisabled = false;
      _usingDemoFallback = true;
      _restaurants = List<RestaurantMock>.from(mockRestaurants);
      _isLoading = false;
    });
  }

  void _startCarouselTimer() {
    _carouselTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_carouselController.hasClients) {
        _carouselCurrentPage = (_carouselCurrentPage + 1) % _featuredRestaurants.length;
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
    final double childAspectRatio = isTablet ? 0.95 : 0.82;
    final int crossAxisCount = isTablet ? 3 : 2;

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
          'Smart Dining Queue',
          style: GoogleFonts.poppins(
            color: const Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFFF97316)),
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
        color: const Color(0xFFF97316),
        child: _buildBody(crossAxisCount, childAspectRatio),
      ),
    );
  }

  Widget _buildBody(int crossAxisCount, double childAspectRatio) {
    if (_isLoading) {
      return _buildShimmerLoading();
    }
    if (_hasError) {
      return _buildErrorState(
        _errorMessage ??
            'Unable to load nearby restaurants.\nPlease check your internet connection.',
      );
    }
    if (_locationDisabled) {
      return _buildErrorState('Enable location access to discover nearby restaurants.');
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

        // AI Dining Insights
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: _buildAiDiningInsights(),
          ),
        ),

        // AI Food Recommendation
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: _buildAiFoodRecommendations(),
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
                  _usingDemoFallback
                      ? 'Popular Restaurants (Demo data)'
                      : 'Popular Restaurants Near You',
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
                    color: const Color(0xFFF97316),
                  ),
                ),
              ],
            ),
          ),
        ),

        // 2-column Grid List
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
                final rest = _restaurants[index];
                return RestaurantGridCard(restaurant: rest)
                    .animate(delay: (100 * index).ms)
                    .fade(duration: 450.ms)
                    .slideY(begin: 0.1, end: 0);
              },
              childCount: _restaurants.length,
            ),
          ),
        ),
      ],
    );
  }

  // ── Featured Restaurant Carousel ──────────────────────────────────────────
  Widget _buildFeaturedCarousel() {
    return Column(
      children: [
        SizedBox(
          height: 280,
          child: PageView.builder(
            controller: _carouselController,
            onPageChanged: (index) {
              _carouselCurrentPage = index;
            },
            itemCount: _featuredRestaurants.length,
            itemBuilder: (context, index) {
              final r = _featuredRestaurants[index];
              return GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => RestaurantDetailsScreen(restaurant: r),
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
                          imageUrl: r.imageUrl,
                          fit: BoxFit.cover,
                        ),
                        // Dark overlay
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.black.withOpacity(0.2), Colors.black.withOpacity(0.75)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                        // Top badges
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
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white24,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.star, color: Color(0xFFF59E0B), size: 12),
                                    const SizedBox(width: 4),
                                    Text('${r.rating}',
                                        style: GoogleFonts.poppins(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Restaurant info overlay
                        Positioned(
                          bottom: 16,
                          left: 18,
                          right: 18,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.name,
                                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                              Text(r.cuisine,
                                  style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w500)),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Icon(Icons.location_on, color: Colors.white70, size: 13),
                                  const SizedBox(width: 4),
                                  Text(r.location, style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11)),
                                  const Spacer(),
                                  const Icon(Icons.access_time, color: Colors.white70, size: 13),
                                  const SizedBox(width: 4),
                                  Text('Avg Wait: ${r.waitTimeMinutes} min', style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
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
                                        child: Text('Join Queue', style: GoogleFonts.poppins(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Container(
                                      height: 36,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(colors: [Color(0xFFF97316), Color(0xFFEA580C)]),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Center(
                                        child: Text('Reserve Table', style: GoogleFonts.poppins(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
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
          count: _featuredRestaurants.length,
          effect: const ExpandingDotsEffect(
            activeDotColor: Color(0xFFF97316),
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

  // ── AI Dining Insights ────────────────────────────────────────────────────
  Widget _buildAiDiningInsights() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFFDE68A)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF59E0B).withOpacity(0.1),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: Color(0xFFD97706), size: 18),
              const SizedBox(width: 8),
              Text(
                '🤖 AI Dining Insights',
                style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFFB45309)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _insightCol('✨ Best Time Today', '3:00 PM – 5:00 PM', 'Less crowd expected', const Color(0xFF166534)),
              Container(width: 1, height: 40, color: const Color(0xFFFEF08A)),
              _insightCol('🔥 Peak Time Alert', '7:00 PM – 9:30 PM', 'Heavy crowd expected', const Color(0xFF991B1B)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _insightCol(String title, String time, String sub, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF78350F), fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(time, style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
          Text(sub, style: GoogleFonts.poppins(fontSize: 9.5, color: const Color(0xFF92400E))),
        ],
      ),
    );
  }

  // ── AI Food Recommendations ───────────────────────────────────────────────
  Widget _buildAiFoodRecommendations() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFECFDF5), Color(0xFFD1FAE5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFA7F3D0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF10B981).withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(
              color: Colors.white70,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.thumb_up, color: Color(0xFF059669), size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🤖 AI Recommended For You',
                  style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF065F46)),
                ),
                const SizedBox(height: 6),
                Text(
                  'Based on your previous orders:\n🍛 Chicken Biryani pairs well with:',
                  style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF047857), height: 1.4),
                ),
                const SizedBox(height: 4),
                Text(
                  '🥤 Fresh Lime Soda  •  🍨 Brownie Sundae',
                  style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF065F46), fontWeight: FontWeight.w500),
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
        const SizedBox(height: 16),
        Container(
          height: 100,
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          childAspectRatio: 0.66,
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
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: _startSimulatedLoading,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF97316),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  child: const Text('Retry', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                OutlinedButton(
                  onPressed: _useDemoFallbackRestaurants,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFF97316),
                    side: const BorderSide(color: Color(0xFFF97316)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  child: const Text('Browse Demo Reference'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Restaurant Grid Card Widget ──────────────────────────────────────────────
class RestaurantGridCard extends StatefulWidget {
  final RestaurantMock restaurant;
  const RestaurantGridCard({super.key, required this.restaurant});

  @override
  State<RestaurantGridCard> createState() => _RestaurantGridCardState();
}

class _RestaurantGridCardState extends State<RestaurantGridCard> {
  bool _isHovered = false;

  Color _getBadgeColor(String qStatus) {
    if (qStatus.contains('Available') || qStatus.contains('Low')) return const Color(0xFF22C55E);
    if (qStatus.contains('Moderate') || qStatus.contains('Recommended')) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _getBadgeColor(widget.restaurant.queueStatus);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => RestaurantDetailsScreen(restaurant: widget.restaurant),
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
                // Top Image
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(23)),
                  child: CachedNetworkImage(
                    imageUrl: widget.restaurant.imageUrl,
                    height: 165,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                
                // Restaurant info
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.restaurant.name,
                          style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.restaurant.cuisine,
                          style: GoogleFonts.poppins(fontSize: 10.5, color: const Color(0xFF64748B), fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.star, color: Color(0xFFF59E0B), size: 12),
                            const SizedBox(width: 3),
                            Text('${widget.restaurant.rating}', style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF334155))),
                            const Spacer(),
                            const Icon(Icons.location_on, color: Color(0xFF94A3B8), size: 12),
                            const SizedBox(width: 3),
                            Text('${widget.restaurant.distanceKm} km', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF64748B))),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Dining Status badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: statusColor.withOpacity(0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6, height: 6,
                                decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 4),
                              Text(widget.restaurant.queueStatus, style: TextStyle(color: statusColor, fontSize: 9, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('⏱ ${widget.restaurant.waitTimeMinutes} min wait',
                                style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF475569))),
                            if (widget.restaurant.preOrderAvailable)
                              Text('🍽 Pre-order',
                                  style: GoogleFonts.poppins(fontSize: 9.5, color: const Color(0xFFF97316), fontWeight: FontWeight.bold)),
                          ],
                        ),
                        const Spacer(),

                        // Join queue button
                        SizedBox(
                          width: double.infinity,
                          height: 32,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [Color(0xFFF97316), Color(0xFFEA580C)]),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Center(
                              child: Text(
                                'Join Queue',
                                style: GoogleFonts.poppins(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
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
