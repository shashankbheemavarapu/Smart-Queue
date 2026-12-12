import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/services/auth_service.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/screens/services/bus_pass_screen.dart';
import 'package:smart_queue/screens/services/nearby_hospitals_screen.dart';
import 'package:smart_queue/screens/services/services_screen.dart';
import 'package:smart_queue/screens/services/temple_booking_dashboard_screen.dart';
import 'package:smart_queue/screens/services/smart_dining_queue_screen.dart';
import 'package:smart_queue/screens/search/search_results_screen.dart';
import 'package:smart_queue/screens/tracking/live_queue_tracking_screen.dart';
import 'package:smart_queue/services/api_service.dart';
import 'package:smart_queue/services/appointment_service.dart';
import 'package:smart_queue/theme/app_colors.dart';

class DashboardView extends StatefulWidget {
  const DashboardView({super.key});

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView>
    with TickerProviderStateMixin {
  final OsmPlacesService _placesService = OsmPlacesService();
  final AppointmentService _appointmentService = AppointmentService();

  Position? _currentPosition;
  List<NearbyPlace> _nearbyHospitals = [];
  bool _isLoadingHospitals = true;
  bool _isHospitalFromCache = false;
  DateTime? _hospitalCachedAt;
  String? _hospitalError;

  Map<String, dynamic>? _aiRecommendation;
  Map<String, dynamic>? _dashboardStats;
  dynamic _nextAppointment;

  // Search state
  final FocusNode _searchFocusNode = FocusNode();
  bool _isSearchFocused = false;
  final String _latestSearchQuery = '';

  // Banner State
  final PageController _bannerController = PageController(
    viewportFraction: 0.93,
  );
  Timer? _bannerTimer;
  int _currentBannerPage = 0;

  // Bottom Nav
  final int _activeTabIndex = 0;

  @override
  void initState() {
    super.initState();

    _searchFocusNode.addListener(() {
      if (!mounted) return;
      setState(() {
        _isSearchFocused = _searchFocusNode.hasFocus;
      });
    });

    _determinePosition();
  }

  Future<void> _determinePosition({bool forceRefresh = false}) async {
    final fallbackPos = OsmPlacesService.defaultFallbackPosition();
    if (!forceRefresh && _nearbyHospitals.isEmpty) {
      final earlySnap = await _placesService.peekCachedNearby(
        position: fallbackPos,
        categoryType: 'Hospitals',
        radiusInMeters: 12000,
      );
      if (mounted && earlySnap != null && earlySnap.places.isNotEmpty) {
        setState(() {
          _currentPosition = fallbackPos;
          _nearbyHospitals = earlySnap.places;
          _isLoadingHospitals = false;
          _isHospitalFromCache = true;
          _hospitalCachedAt = earlySnap.cachedAt;
          _hospitalError = null;
        });
        _startBannerTimer();
      }
    }

    final targetPos = await _placesService.getCurrentOrFallbackPosition(
      forceRefresh: forceRefresh,
    );
    if (mounted) {
      setState(() => _currentPosition = targetPos);
      _fetchNearbyHospitals(targetPos, forceRefresh: forceRefresh);
    }
  }

  Future<void> _fetchNearbyHospitals(
    Position pos, {
    bool forceRefresh = false,
  }) async {
    final hasExistingHospitals = _nearbyHospitals.isNotEmpty;
    setState(() {
      if (!hasExistingHospitals) {
        _isLoadingHospitals = true;
      }
      _hospitalError = null;
    });
    QueueRepository().seedSampleQueuesIfNeeded();

    try {
      final placesFuture = _placesService.getNearbyPlaces(
        position: pos,
        categoryType: 'Hospitals',
        radiusInMeters: 12000,
        forceRefresh: forceRefresh,
      );
      final secondaryFuture = Future.wait<dynamic>([
        ApiService.getRecommendation(),
        _appointmentService.getAppointments(),
        ApiService.getDashboardStats(),
      ]);

      final secondary = await secondaryFuture;
      if (mounted) {
        final apps = secondary[1] as List<dynamic>;
        setState(() {
          _aiRecommendation = secondary[0] as Map<String, dynamic>?;
          _dashboardStats = secondary[2] as Map<String, dynamic>?;
          if (apps.isNotEmpty) {
            _nextAppointment = apps.first;
          }
        });
      }

      final results = await placesFuture;
      if (mounted) {
        setState(() {
          _nearbyHospitals = results.toList();
          _isLoadingHospitals = false;
          _isHospitalFromCache = _placesService.lastResultFromCache;
          _hospitalCachedAt = _placesService.lastCachedAt;
          _hospitalError = null;
        });
        _startBannerTimer();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingHospitals = false;
          if (!hasExistingHospitals) {
            _hospitalError = e is OsmPlacesException
                ? e.message
                : 'Unable to load nearby hospitals right now.';
          }
        });
      }
    }
  }

  void _startBannerTimer() {
    _bannerTimer?.cancel();
    if (_nearbyHospitals.isEmpty) return;

    _bannerTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (_bannerController.hasClients) {
        final nextPage =
            (_currentBannerPage + 1) %
            (_nearbyHospitals.length > 5 ? 5 : _nearbyHospitals.length);
        _bannerController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  String _getUserDisplayName() => AuthService().currentUserDisplayName;

  String? _getUserPhotoUrl() {
    if (Firebase.apps.isNotEmpty) {
      return FirebaseAuth.instance.currentUser?.photoURL;
    }
    return null;
  }

  void _showComingSoon(String serviceName) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$serviceName — Coming soon!')));
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  void dispose() {
    _placesService.dispose();
    _bannerTimer?.cancel();
    _bannerController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.isDesktop;
    final bottomPadding = context.isMobile ? 120.0 : 32.0;

    return Scaffold(
      backgroundColor: context.colors.background,
      body: SafeArea(
        bottom: false,
        child: DesktopScrollbar(
          child: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: bottomPadding),
            child: ResponsiveCenter(
              maxWidth: 1200,
              applyHorizontalPadding: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isDesktop)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: 5,
                            child: _buildDashboardHeader(
                              horizontalPadding: 0,
                              topPadding: 0,
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 6,
                            child: _buildSmartSearchBar(horizontalPadding: 0),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    _buildDashboardHeader(),
                    const SizedBox(height: 16),
                    _buildSmartSearchBar(),
                  ],
                  const SizedBox(height: 24),
                  _buildDynamicHospitalBanner(),
                  const SizedBox(height: 24),
                  _buildPhotoCategoriesRow(),
                  const SizedBox(height: 24),
                  _buildLiveAnalytics(),
                  const SizedBox(height: 24),
                  _buildNextAppointmentCard(),
                  const SizedBox(height: 32),
                  _buildPopularHospitalsHeader(),
                  const SizedBox(height: 16),
                  _buildPopularHospitalsList(),
                  const SizedBox(height: 32),
                  _buildDynamicAiRecommendation(),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardHeader({
    double horizontalPadding = 24,
    double topPadding = 16,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        topPadding,
        horizontalPadding,
        0,
      ),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Builder(
              builder: (context) {
                final photoUrl = _getUserPhotoUrl();
                final name = _getUserDisplayName();
                final initial = name.isNotEmpty ? name[0].toUpperCase() : 'Q';
                return CircleAvatar(
                  radius: 24,
                  backgroundColor: context.colors.primary,
                  backgroundImage:
                      (photoUrl != null && photoUrl.trim().isNotEmpty)
                      ? NetworkImage(photoUrl)
                      : null,
                  child: (photoUrl == null || photoUrl.trim().isEmpty)
                      ? Text(
                          initial,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        )
                      : null,
                );
              },
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hi, ${_getUserDisplayName()} 👋',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: context.colors.textPrimary,
                  ),
                ),
                Text(
                  _getGreeting(),
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: context.colors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _showNotificationsSheet,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.colors.cardBackground,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 15,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      Icons.notifications_outlined,
                      color: context.colors.textPrimary,
                      size: 26,
                    ),
                    if (_nextAppointment != null || _aiRecommendation != null)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSmartSearchBar({double horizontalPadding = 24}) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    SearchResultsScreen(currentPosition: _currentPosition),
              ),
            );
          },
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              color: context.colors.cardBackground,
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 16, right: 12),
                  child: Icon(
                    Icons.search_rounded,
                    color: context.colors.textSecondary,
                    size: 24,
                  ),
                ),
                Expanded(
                  child: Text(
                    'Search hospitals, temples, restaurants...',
                    style: GoogleFonts.inter(
                      color: context.colors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Color(0xFFE0E7FF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      color: Color(0xFF2563EB),
                      size: 20,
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

  Widget _buildDynamicHospitalBanner() {
    if (_isLoadingHospitals) {
      return Container(
        height: 200,
        margin: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: context.colors.cardBackground,
          borderRadius: BorderRadius.circular(24),
        ),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_nearbyHospitals.isEmpty) {
      return const SizedBox.shrink();
    }

    final bannerHospitals = _nearbyHospitals.take(5).toList();

    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: SizedBox(
            height: context.isDesktop ? 280 : 240,
            child: PageView.builder(
              controller: _bannerController,
              onPageChanged: (index) {
                setState(() {
                  _currentBannerPage = index;
                });
              },
              itemCount: bannerHospitals.length,
              itemBuilder: (context, index) {
                final hospital = bannerHospitals[index];
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(
                          imageUrl:
                              hospital.imageUrl ??
                              'https://images.unsplash.com/photo-1587351021759-3e566b6af7cc?q=80&w=800&auto=format&fit=crop',
                          fit: BoxFit.cover,
                          errorWidget: (context, url, error) => Container(
                            color: context.colors.iceBlue,
                            child: Center(
                              child: Icon(
                                Icons.broken_image_rounded,
                                size: 48,
                                color: context.colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.4),
                                Colors.black.withValues(alpha: 0.8),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(20.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF22C55E),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'OPEN NOW',
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.location_on_outlined,
                                          color: Colors.white,
                                          size: 12,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          hospital.avgWaitMinutes > 0
                                              ? '${hospital.avgWaitMinutes} min'
                                              : '${hospital.distanceInKm.toStringAsFixed(1)} km',
                                          style: GoogleFonts.inter(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    hospital.name,
                                    style: GoogleFonts.poppins(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    hospital.address,
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white.withValues(
                                        alpha: 0.8,
                                      ),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                LiveQueueTrackingScreen(
                                                  placeId: hospital.placeId,
                                                  placeName: hospital.name,
                                                  hospitalId: int.tryParse(
                                                    hospital.placeId,
                                                  ),
                                                ),
                                          ),
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xFF2563EB,
                                        ),
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        'Live Queue',
                                        style: GoogleFonts.inter(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                        ),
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
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        AnimatedSmoothIndicator(
          activeIndex: _currentBannerPage,
          count: bannerHospitals.length,
          effect: const ExpandingDotsEffect(
            dotHeight: 6,
            dotWidth: 6,
            spacing: 6,
            activeDotColor: Color(0xFF2563EB),
            dotColor: Color(0xFFCBD5E1),
          ),
        ),
      ],
    );
  }

  Widget _buildPhotoCategoriesRow() {
    final nearestHospitalImage =
        _nearbyHospitals.isNotEmpty && _nearbyHospitals.first.imageUrl != null
        ? _nearbyHospitals.first.imageUrl!
        : 'https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d?q=80&w=300&auto=format&fit=crop';

    final hospitalCount = _nearbyHospitals.length;

    final services = [
      _ServiceItem(
        title: 'Hospitals',
        subtitle: hospitalCount > 0 ? '$hospitalCount Nearby' : 'Nearby Search',
        imageUrl: nearestHospitalImage,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NearbyHospitalsScreen()),
          );
        },
      ),
      _ServiceItem(
        title: 'Temples',
        subtitle: 'Book Darshan',
        imageUrl:
            'https://images.unsplash.com/photo-1601056581177-3eec57813ba6?q=80&w=500&auto=format&fit=crop',
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const TempleBookingDashboardScreen(),
            ),
          );
        },
      ),
      _ServiceItem(
        title: 'Restaurants',
        subtitle: 'Smart Dining',
        imageUrl:
            'https://images.unsplash.com/photo-1552566626-52f8b828add9?q=80&w=500&auto=format&fit=crop',
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SmartDiningQueueScreen()),
          );
        },
      ),
      _ServiceItem(
        title: 'Govt Offices',
        subtitle: 'Civic Queues',
        imageUrl:
            'https://images.unsplash.com/photo-1541872703-74c5e44368f9?q=80&w=500&auto=format&fit=crop',
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                backgroundColor: context.colors.background,
                appBar: AppBar(
                  title: const Text('Government Offices'),
                  backgroundColor: context.colors.cardBackground,
                  foregroundColor: context.colors.textPrimary,
                  elevation: 0,
                ),
                body: ServicesScreen(
                  currentPosition: _currentPosition,
                  initialCategory: 'Govt Office',
                ),
              ),
            ),
          );
        },
      ),
      _ServiceItem(
        title: 'Bus Pass',
        subtitle: 'Pass & Renewal',
        imageUrl:
            'https://images.unsplash.com/photo-1544620347-c4fd4a3d5957?q=80&w=500&auto=format&fit=crop',
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const BusPassScreen()),
          );
        },
      ),
      _ServiceItem(
        title: 'College',
        subtitle: 'Coming Soon',
        imageUrl:
            'https://images.unsplash.com/photo-1562774053-701939374585?q=80&w=500&auto=format&fit=crop',
        onTap: () => _showComingSoon('College'),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              const Icon(
                Icons.flash_on_rounded,
                color: Color(0xFF2563EB),
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Quick Services',
                  style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: context.colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final maxExtent = context.isMobile
                ? (constraints.maxWidth / 2) - 8
                : (context.isTablet ? 260.0 : 280.0);

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ResponsiveGrid.builder(
                maxCrossAxisExtent: maxExtent.clamp(160.0, 300.0),
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                mainAxisExtent: context.isDesktop ? 245 : 235,
                itemCount: services.length,
                itemBuilder: (context, index) {
                  final item = services[index];
                  return _QuickServiceCard(
                    title: item.title,
                    subtitle: item.subtitle,
                    imageUrl: item.imageUrl,
                    onTap: item.onTap,
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildLiveAnalytics() {
    final totalHospitals = _nearbyHospitals.length;
    final joinedCount = _dashboardStats?['queues_joined']?.toString() ?? '0';
    final timeSaved = _dashboardStats?['time_saved']?.toString() ?? '0m';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Expanded(
            child: _buildStatCard(
              title: 'Nearby Venues',
              value: '$totalHospitals',
              badgeColor: const Color(0xFF22C55E),
              badgeText: 'OSM',
              trendText: '',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard(
              title: 'Time Saved',
              value: timeSaved,
              badgeColor: const Color(0xFF2563EB),
              badgeText: 'YOURS',
              trendText: '',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard(
              title: 'Queues Joined',
              value: joinedCount,
              badgeColor: const Color(0xFF8B5CF6),
              badgeText: 'SYNC',
              trendText: '',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required Color badgeColor,
    required String badgeText,
    required String trendText,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trendText.isNotEmpty)
                Text(
                  trendText,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: context.colors.textPrimary,
              height: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badgeText,
              style: GoogleFonts.inter(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                color: badgeColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNextAppointmentCard() {
    if (_nextAppointment == null) return const SizedBox.shrink();

    final appt = _nextAppointment as Map<String, dynamic>;
    final hospitalName = appt['hospital_name'] ?? 'Hospital';
    final doctorName = appt['doctor_name'] ?? 'Doctor';
    final date = appt['appointment_date'] ?? 'Today';
    final time = appt['appointment_time'] ?? 'Now';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFFD1FAE5), // Mint Green
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF10B981).withValues(alpha: 0.15),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Your Next Appointment',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF047857),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Upcoming',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF047857),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.local_hospital_rounded,
                    color: Color(0xFF047857),
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        doctorName,
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF064E3B),
                        ),
                      ),
                      Text(
                        'Specialist',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF047857),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 16,
                        color: Color(0xFF047857),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        date,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF064E3B),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        size: 16,
                        color: Color(0xFF047857),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        time,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF064E3B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.local_hospital_rounded,
                  size: 16,
                  color: Color(0xFF047857),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hospitalName,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF064E3B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPopularHospitalsHeader() {
    String? cacheHint;
    if (_isHospitalFromCache && _hospitalCachedAt != null) {
      final mins = DateTime.now().difference(_hospitalCachedAt!).inMinutes;
      cacheHint = mins <= 0 ? 'Cached just now' : 'Cached ${mins}m ago';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Popular Hospitals Near You',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: context.colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (cacheHint != null)
                  Text(
                    cacheHint,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: context.colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NearbyHospitalsScreen()),
            ),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                'See all',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF2563EB),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPopularHospitalsList() {
    if (_isLoadingHospitals) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final popularHospitals = _nearbyHospitals
        .where((h) => h.distanceInKm <= 50.0)
        .toList();

    if (_hospitalError != null && popularHospitals.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: context.colors.cardBackground,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: context.colors.error.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.cloud_off_rounded, color: context.colors.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Could not load nearby hospitals',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _hospitalError!,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: context.colors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => _determinePosition(forceRefresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (popularHospitals.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 24),
        child: Text('No hospitals found nearby.'),
      );
    }

    if (!context.isMobile) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ResponsiveGrid.builder(
          maxCrossAxisExtent: 340,
          mainAxisExtent: 258,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          itemCount: popularHospitals.length,
          itemBuilder: (context, index) {
            final hospital = popularHospitals[index];
            return _buildPopularHospitalCard(hospital, width: null);
          },
        ),
      );
    }

    return SizedBox(
      height: 250,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: popularHospitals.length,
        itemBuilder: (context, index) {
          final hospital = popularHospitals[index];
          return _buildPopularHospitalCard(hospital, width: 220);
        },
      ),
    );
  }

  Widget _buildPopularHospitalCard(NearbyPlace hospital, {double? width}) {
    return ResponsiveHoverCard(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: width,
        margin: width != null
            ? const EdgeInsets.symmetric(horizontal: 8)
            : EdgeInsets.zero,
        decoration: BoxDecoration(
          color: context.colors.cardBackground,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              child: Stack(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 125),
                    child: CachedNetworkImage(
                      imageUrl:
                          hospital.imageUrl ??
                          'https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d?q=80&w=300&auto=format&fit=crop',
                      height: 120,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorWidget: (context, url, error) => Container(
                        height: 120,
                        width: double.infinity,
                        color: context.colors.iceBlue,
                        child: Center(
                          child: Icon(
                            Icons.broken_image_rounded,
                            size: 36,
                            color: context.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.colors.cardBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            color: Colors.orange,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${hospital.rating}',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: context.colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hospital.name,
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: context.colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hospital.address,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: context.colors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.directions_walk_rounded,
                            size: 14,
                            color: Color(0xFF22C55E),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${hospital.distanceInKm.toStringAsFixed(1)} km',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF22C55E),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '~${hospital.avgWaitMinutes} min wait',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFF59E0B),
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
    );
  }

  void _showNotificationsSheet() {
    showAdaptiveSheet(
      context: context,
      builder: (sheetCtx) {
        final items = <Map<String, String>>[];
        if (_nextAppointment != null) {
          final appt = _nextAppointment as Map<String, dynamic>;
          items.add({
            'title': 'Upcoming Appointment',
            'subtitle':
                '${appt['hospital_name'] ?? appt['placeName'] ?? 'Hospital'} • ${appt['appointment_time'] ?? ''}',
          });
        }
        if (_aiRecommendation != null) {
          items.add({
            'title': 'Queue Recommendation',
            'subtitle':
                '${_aiRecommendation!['name'] ?? 'Nearby Service'}: ${_aiRecommendation!['reason'] ?? ''}',
          });
        }

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Notifications',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(sheetCtx),
                  ),
                ],
              ),
              const Divider(),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'No queue notifications right now.',
                      style: GoogleFonts.inter(
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ),
                )
              else
                ...items.map(
                  (item) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: context.colors.primary.withValues(
                        alpha: 0.12,
                      ),
                      child: Icon(
                        Icons.notifications_active_outlined,
                        color: context.colors.primary,
                      ),
                    ),
                    title: Text(
                      item['title']!,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(item['subtitle']!),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDynamicAiRecommendation() {
    final isLiveQueueBased = _aiRecommendation != null;
    final title =
        _aiRecommendation?['name']?.toString() ??
        (_nearbyHospitals.isNotEmpty
            ? _nearbyHospitals.first.name
            : 'Nearest Service');
    final heading = isLiveQueueBased
        ? 'Smart Queue Pick (Live Data)'
        : 'Nearest Venue (Distance Heuristic)';
    final message =
        _aiRecommendation?['reason']?.toString() ??
        (_nearbyHospitals.isNotEmpty
            ? '$title is currently the closest option (${_nearbyHospitals.first.distanceInKm.toStringAsFixed(1)} km away).'
            : 'Open Services to view live Firestore wait times near you.');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF2563EB), Color(0xFF8B5CF6), Color(0xFF06B6D4)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF8B5CF6).withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const FaIcon(
                FontAwesomeIcons.wandMagicSparkles,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    heading,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.9),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_forward_rounded,
                color: Color(0xFF8B5CF6),
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ServiceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String imageUrl;
  final VoidCallback? onTap;
  final String? badgeText;
  final String? description;

  const ServiceCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    this.onTap,
    this.badgeText,
    this.description,
  });

  @override
  Widget build(BuildContext context) {
    Widget card = Container(
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: Stack(
              children: [
                CachedNetworkImage(
                  imageUrl: imageUrl,
                  height: 110,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(
                    height: 110,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.grey.shade200,
                          Colors.grey.shade100,
                          Colors.grey.shade200,
                        ],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                    ),
                    child: const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Color(0xFF3B82F6),
                        ),
                      ),
                    ),
                  ),
                  errorWidget: (context, url, error) {
                    IconData fallbackIcon = Icons.image_not_supported_rounded;
                    List<Color> gradientColors = [
                      const Color(0xFFEFF6FF),
                      const Color(0xFFDBEAFE),
                    ];
                    Color iconColor = const Color(0xFF3B82F6);

                    final t = title.toLowerCase();
                    if (t.contains('hospital')) {
                      fallbackIcon = FontAwesomeIcons.hospital;
                      gradientColors = [
                        const Color(0xFFE0F2FE),
                        const Color(0xFFBAE6FD),
                      ];
                      iconColor = const Color(0xFF0284C7);
                    } else if (t.contains('temple')) {
                      fallbackIcon = FontAwesomeIcons.placeOfWorship;
                      gradientColors = [
                        const Color(0xFFFEF3C7),
                        const Color(0xFFFDE68A),
                      ];
                      iconColor = const Color(0xFFD97706);
                    } else if (t.contains('restaurant')) {
                      fallbackIcon = FontAwesomeIcons.utensils;
                      gradientColors = [
                        const Color(0xFFFEE2E2),
                        const Color(0xFFFECACA),
                      ];
                      iconColor = const Color(0xFFDC2626);
                    } else if (t.contains('gov')) {
                      fallbackIcon = FontAwesomeIcons.landmark;
                      gradientColors = [
                        const Color(0xFFF1F5F9),
                        const Color(0xFFE2E8F0),
                      ];
                      iconColor = const Color(0xFF475569);
                    } else if (t.contains('bus')) {
                      fallbackIcon = FontAwesomeIcons.bus;
                      gradientColors = [
                        const Color(0xFFECFDF5),
                        const Color(0xFFA7F3D0),
                      ];
                      iconColor = const Color(0xFF059669);
                    } else if (t.contains('college')) {
                      fallbackIcon = FontAwesomeIcons.graduationCap;
                      gradientColors = [
                        const Color(0xFFF3E8FF),
                        const Color(0xFFE9D5FF),
                      ];
                      iconColor = const Color(0xFF7C3AED);
                    }

                    return Container(
                      height: 110,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Center(
                        child: FaIcon(
                          fallbackIcon,
                          color: iconColor.withOpacity(0.7),
                          size: 32,
                        ),
                      ),
                    );
                  },
                ),
                if (badgeText != null)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            badgeText!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                if (description != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    description!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFEA580C),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return GestureDetector(onTap: onTap, child: card);
    }
    return card;
  }
}

class _ServiceItem {
  final String title;
  final String subtitle;
  final String imageUrl;
  final VoidCallback? onTap;

  const _ServiceItem({
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    this.onTap,
  });
}

class _QuickServiceCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final String imageUrl;
  final VoidCallback? onTap;

  const _QuickServiceCard({
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    this.onTap,
  });

  @override
  State<_QuickServiceCard> createState() => _QuickServiceCardState();
}

class _QuickServiceCardState extends State<_QuickServiceCard> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 1.0, end: _isPressed ? 0.97 : 1.0),
      duration: const Duration(milliseconds: 120),
      builder: (context, scale, child) {
        return Transform.scale(scale: scale, child: child);
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) => setState(() => _isPressed = false),
          onTapCancel: () => setState(() => _isPressed = false),
          borderRadius: BorderRadius.circular(20),
          splashColor: const Color(0xFF2563EB).withValues(alpha: 0.08),
          highlightColor: Colors.transparent,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: context.colors.cardBackground,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Theme.of(context).dividerColor,
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Full-Width Banner Image
                Expanded(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(19),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(
                          imageUrl: widget.imageUrl,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                          placeholder: (context, url) => Container(
                            color: const Color(0xFFF1F5F9),
                            child: const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF2563EB),
                                ),
                              ),
                            ),
                          ),
                          errorWidget: (context, url, error) {
                            IconData fallbackIcon =
                                Icons.space_dashboard_rounded;
                            List<Color> bgGradient = [
                              const Color(0xFF3B82F6),
                              const Color(0xFF1D4ED8),
                            ];
                            Color iconColor = Colors.white;

                            final t = widget.title.toLowerCase();
                            if (t.contains('hospital')) {
                              fallbackIcon = FontAwesomeIcons.hospital;
                              bgGradient = [
                                const Color(0xFF0284C7),
                                const Color(0xFF0369A1),
                              ];
                            } else if (t.contains('temple')) {
                              fallbackIcon = FontAwesomeIcons.placeOfWorship;
                              bgGradient = [
                                const Color(0xFFD97706),
                                const Color(0xFFB45309),
                              ];
                            } else if (t.contains('restaurant')) {
                              fallbackIcon = FontAwesomeIcons.utensils;
                              bgGradient = [
                                const Color(0xFFEF4444),
                                const Color(0xFFB91C1C),
                              ];
                            } else if (t.contains('gov')) {
                              fallbackIcon = FontAwesomeIcons.landmark;
                              bgGradient = [
                                const Color(0xFF475569),
                                const Color(0xFF334155),
                              ];
                            } else if (t.contains('bus')) {
                              fallbackIcon = FontAwesomeIcons.bus;
                              bgGradient = [
                                const Color(0xFF10B981),
                                const Color(0xFF047857),
                              ];
                            } else if (t.contains('college')) {
                              fallbackIcon = FontAwesomeIcons.graduationCap;
                              bgGradient = [
                                const Color(0xFF8B5CF6),
                                const Color(0xFF6D28D9),
                              ];
                            }

                            return Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: bgGradient,
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    shape: BoxShape.circle,
                                  ),
                                  child: FaIcon(
                                    fallbackIcon,
                                    color: iconColor,
                                    size: 24,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        // Soft subtle gradient overlay at bottom of image for sleek visual depth
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          height: 24,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.15),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Bottom Details Section
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: context.colors.textPrimary,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: context.colors.textSecondary,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 11,
                            color: context.colors.textSecondary,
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
      ),
    );
  }
}
