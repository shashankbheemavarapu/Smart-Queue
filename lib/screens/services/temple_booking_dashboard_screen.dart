import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../models/temple_booking_mock.dart';
import '../../services/osm_places_service.dart';
import '../../theme/app_colors.dart';
import 'temple_details_screen.dart';

class TempleBookingDashboardScreen extends StatefulWidget {
  const TempleBookingDashboardScreen({super.key});

  @override
  State<TempleBookingDashboardScreen> createState() =>
      _TempleBookingDashboardScreenState();
}

class _TempleBookingDashboardScreenState
    extends State<TempleBookingDashboardScreen> {
  final PageController _carouselController = PageController();
  final TextEditingController _searchController = TextEditingController();
  Timer? _carouselTimer;
  int _carouselCurrentPage = 0;

  bool _isLoading = true;
  bool _isRefreshingLive = false;
  bool _isFromCache = false;
  DateTime? _cachedAt;
  bool _hasError = false;
  bool _locationDisabled = false;
  String? _errorMessage;

  String _searchQuery = '';
  String _activeFilter = 'Nearest';

  final OsmPlacesService _placesService = OsmPlacesService();
  List<TempleBookingMock> _allTemples = [];
  bool _usingDemoFallback = false;

  List<TempleBookingMock> get _filteredTemples {
    Iterable<TempleBookingMock> items = _allTemples;
    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      items = items.where(
        (t) =>
            t.name.toLowerCase().contains(q) ||
            t.location.toLowerCase().contains(q),
      );
    }
    if (_activeFilter == 'Verified Hours') {
      items = items.where((t) => !t.hasVerifiedHours || t.status == 'OPEN NOW');
    }
    final list = items.toList();
    list.sort((a, b) {
      if (_activeFilter == 'Verified Hours') {
        final av = a.hasVerifiedHours ? 1 : 0;
        final bv = b.hasVerifiedHours ? 1 : 0;
        if (bv != av) return bv.compareTo(av);
      }
      return (a.distanceKm ?? 9999.0).compareTo(b.distanceKm ?? 9999.0);
    });
    return list;
  }

  List<TempleBookingMock> get _featuredTemples => _filteredTemples.isNotEmpty
      ? _filteredTemples.take(5).toList()
      : _allTemples.take(5).toList();

  @override
  void initState() {
    super.initState();
    _loadNearbyTemples();
    _startCarouselTimer();
  }

  @override
  void dispose() {
    _placesService.dispose();
    _carouselTimer?.cancel();
    _carouselController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadNearbyTemples({bool forceRefresh = false}) async {
    final fallbackPos = OsmPlacesService.defaultFallbackPosition();
    bool renderedCache = _allTemples.isNotEmpty && !_usingDemoFallback;

    if (!forceRefresh && !renderedCache) {
      final earlySnap = await _placesService.peekCachedNearby(
        position: fallbackPos,
        categoryType: 'Temple',
        radiusInMeters: 12000,
      );
      if (mounted && earlySnap != null && earlySnap.places.isNotEmpty) {
        renderedCache = true;
        setState(() {
          _allTemples = earlySnap.places
              .map(TempleBookingMock.fromNearbyPlace)
              .toList();
          _isLoading = false;
          _isFromCache = true;
          _isRefreshingLive = !earlySnap.isFresh;
          _cachedAt = earlySnap.cachedAt;
          _hasError = false;
          _locationDisabled = false;
          _usingDemoFallback = false;
        });
      }
    }

    if (mounted) {
      setState(() {
        if (!renderedCache) {
          _isLoading = true;
        } else {
          _isRefreshingLive = true;
        }
        _hasError = false;
        _locationDisabled = false;
        _errorMessage = null;
      });
    }

    try {
      final pos = await _placesService.getCurrentOrFallbackPosition(
        forceRefresh: forceRefresh,
      );
      final places = await _placesService.getNearbyPlaces(
        position: pos,
        categoryType: 'Temple',
        radiusInMeters: 12000,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      final mapped = places.map(TempleBookingMock.fromNearbyPlace).toList();
      setState(() {
        _allTemples = mapped;
        _isLoading = false;
        _isRefreshingLive = false;
        _isFromCache = _placesService.lastResultFromCache;
        _cachedAt = _placesService.lastCachedAt;
        _usingDemoFallback = false;
        _hasError = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isRefreshingLive = false;
        if (!renderedCache) {
          _hasError = true;
          _errorMessage = e is OsmPlacesException
              ? e.message
              : 'Unable to load nearby temples. Please check your internet connection and tap Retry.';
        }
      });
    }
  }

  void _useDemoFallbackTemples() {
    setState(() {
      _hasError = false;
      _locationDisabled = false;
      _isFromCache = false;
      _usingDemoFallback = true;
      _allTemples = List<TempleBookingMock>.from(mockTemples);
      _isLoading = false;
    });
  }

  void _startCarouselTimer() {
    _carouselTimer?.cancel();
    _carouselTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      final count = _featuredTemples.length;
      if (count > 1 && _carouselController.hasClients) {
        _carouselCurrentPage = (_carouselCurrentPage + 1) % count;
        _carouselController.animateToPage(
          _carouselCurrentPage,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        backgroundColor: context.colors.cardBackground,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.colors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Darshan Queue & Temples',
          style: GoogleFonts.poppins(
            color: context.colors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh live temples',
            icon: const Icon(Icons.refresh, color: Color(0xFFEA580C)),
            onPressed: () => _loadNearbyTemples(forceRefresh: true),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadNearbyTemples(forceRefresh: true),
        color: const Color(0xFFEA580C),
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return _buildShimmerLoading();
    }
    if (_hasError) {
      return _buildErrorState(
        _errorMessage ??
            'Unable to load temple queue information.\nPlease check your internet connection.',
      );
    }
    if (_locationDisabled) {
      return _buildErrorState('Enable location access to find nearby temples.');
    }

    final visibleTemples = _filteredTemples;

    return DesktopScrollbar(
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        child: ResponsiveCenter(
          maxWidth: 1200,
          applyHorizontalPadding: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_featuredTemples.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: _buildFeaturedCarousel(),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: _buildSearchAndFilterBar(),
              ),
              if (_isFromCache && _cachedAt != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: _buildCachedBanner(),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: _buildAiRecommendationCard(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _usingDemoFallback
                            ? 'Sample Temples (Demo Reference Data)'
                            : 'Temples Near You (${visibleTemples.length})',
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: context.colors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_searchQuery.isNotEmpty || _activeFilter != 'Nearest')
                      InkWell(
                        onTap: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _activeFilter = 'Nearest';
                          });
                        },
                        child: Text(
                          'Show all',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFEA580C),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (visibleTemples.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.temple_hindu_outlined,
                          size: 48,
                          color: context.colors.textSecondary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _allTemples.isEmpty
                              ? 'No temples returned by OpenStreetMap for this radius.'
                              : 'No temples match "${_searchQuery.trim()}".',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: context.colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            if (_searchQuery.isNotEmpty ||
                                _activeFilter != 'Nearest')
                              OutlinedButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {
                                    _searchQuery = '';
                                    _activeFilter = 'Nearest';
                                  });
                                },
                                child: const Text('Clear Filter'),
                              ),
                            ElevatedButton(
                              onPressed: () =>
                                  _loadNearbyTemples(forceRefresh: true),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFEA580C),
                                foregroundColor: Colors.white,
                              ),
                              child: const Text('Retry Search'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: ResponsiveGrid.builder(
                    maxCrossAxisExtent: context.isMobile ? 220 : 280,
                    mainAxisExtent: context.isMobile ? 415 : 400,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    itemCount: visibleTemples.length,
                    itemBuilder: (context, index) {
                      final temple = visibleTemples[index];
                      return TempleGridCard(temple: temple)
                          .animate(delay: (50 * index).ms)
                          .fade(duration: 350.ms)
                          .slideY(begin: 0.06, end: 0);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchAndFilterBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            hintText: 'Search temple name or area...',
            prefixIcon: const Icon(Icons.search, color: Color(0xFFEA580C)),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            filled: true,
            fillColor: context.colors.cardBackground,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Theme.of(context).dividerColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Theme.of(context).dividerColor),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ['Nearest', 'Verified Hours'].map((chip) {
            final selected = _activeFilter == chip;
            return ChoiceChip(
              label: Text(chip),
              selected: selected,
              selectedColor: const Color(0xFFEA580C).withValues(alpha: 0.16),
              onSelected: (_) => setState(() => _activeFilter = chip),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildCachedBanner() {
    final mins = DateTime.now().difference(_cachedAt!).inMinutes;
    final age = mins <= 0 ? 'just now' : '${mins}m ago';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFEA580C).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFEA580C).withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.history, size: 16, color: Color(0xFFEA580C)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _isRefreshingLive
                  ? 'Showing cached OSM temples ($age) • Refreshing...'
                  : 'Showing cached OSM temples (updated $age)',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: context.colors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Featured Temple Carousel ───────────────────────────────────────────────
  Widget _buildFeaturedCarousel() {
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: SizedBox(
            height: context.isDesktop ? 280 : 240,
            child: PageView.builder(
              controller: _carouselController,
              onPageChanged: (index) {
                _carouselCurrentPage = index;
              },
              itemCount: _featuredTemples.length,
              itemBuilder: (context, index) {
                final t = _featuredTemples[index];
                return GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => TempleDetailsScreen(temple: t),
                    ),
                  ),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.12),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // Image
                          t.imageUrl.startsWith('http')
                              ? CachedNetworkImage(
                                  imageUrl: t.imageUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: (context, url, error) =>
                                      Container(
                                        color: context.colors.iceBlue,
                                        child: Center(
                                          child: Icon(
                                            Icons.temple_hindu_rounded,
                                            size: 48,
                                            color: context.colors.textSecondary,
                                          ),
                                        ),
                                      ),
                                )
                              : t.imageUrl.isNotEmpty
                              ? Image.asset(
                                  t.imageUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      Container(
                                        color: context.colors.iceBlue,
                                        child: Center(
                                          child: Icon(
                                            Icons.temple_hindu_rounded,
                                            size: 48,
                                            color: context.colors.textSecondary,
                                          ),
                                        ),
                                      ),
                                )
                              : Container(
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Color(0xFFEA580C),
                                        Color(0xFFB45309),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                  ),
                                  child: const Center(
                                    child: Icon(
                                      Icons.temple_hindu_rounded,
                                      size: 56,
                                      color: Colors.white54,
                                    ),
                                  ),
                                ),
                          // Dark overlay
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.black.withOpacity(0.2),
                                  Colors.black.withOpacity(0.7),
                                ],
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
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: t.status == 'CLOSED'
                                        ? const Color(0xFFEF4444)
                                        : (t.status == 'HOURS N/A'
                                              ? const Color(0xFF475569)
                                              : const Color(0xFF22C55E)),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    t.status,
                                    style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (t.isReferenceSchedule)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF8B5CF6),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'DEMO REFERENCE',
                                      style: GoogleFonts.poppins(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  )
                                else if (t.distanceKm != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '${t.distanceKm!.toStringAsFixed(1)} km away',
                                      style: GoogleFonts.poppins(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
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
                                Text(
                                  t.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  t.isReferenceSchedule
                                      ? 'Reference Schedule (Sample)'
                                      : (t.hasVerifiedHours
                                            ? 'Hours: ${t.openingHoursRaw}'
                                            : 'Verified OpenStreetMap Temple'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on,
                                      color: Colors.white70,
                                      size: 13,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        t.location,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.poppins(
                                          color: Colors.white70,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.queue,
                                      color: Colors.white70,
                                      size: 13,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        t.waitTime,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.poppins(
                                          color: Colors.white70,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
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
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                        ),
                                        child: Center(
                                          child: Text(
                                            'View Queue',
                                            style: GoogleFonts.poppins(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Container(
                                        height: 36,
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFFF59E0B),
                                              Color(0xFFEA580C),
                                            ],
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                        ),
                                        child: Center(
                                          child: Text(
                                            'Book Darshan',
                                            style: GoogleFonts.poppins(
                                              color: Colors.white,
                                              fontSize: 11,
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
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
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

  // ── Live Temple Insights Banner ────────────────────────────────────────────
  Widget _buildAiRecommendationCard() {
    final nearest = _filteredTemples.isNotEmpty ? _filteredTemples.first : null;
    final headline = _usingDemoFallback
        ? 'Showing sample reference schedule'
        : (nearest != null
              ? 'Nearest: ${nearest.name}${nearest.distanceKm != null ? ' (${nearest.distanceKm!.toStringAsFixed(1)} km)' : ''}'
              : 'Searching OpenStreetMap temples');
    final subline = _usingDemoFallback
        ? 'Unverified demo figures shown because live OpenStreetMap lookup was skipped.'
        : 'Open any temple to check verified OSM timings, contact details, map directions, and live Firestore queue status.';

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
            child: const Icon(
              Icons.temple_hindu,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _usingDemoFallback
                      ? 'Demo Reference Guide'
                      : 'Live Temple Directory',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  headline,
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subline,
                  style: GoogleFonts.poppins(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.4,
                  ),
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
              children: List.generate(
                4,
                (index) => Container(
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
          ],
        )
        .animate(onPlay: (controller) => controller.repeat(reverse: true))
        .fade(begin: 0.5, end: 0.8, duration: 800.ms);
  }

  // ── Error State / Location Disabled ────────────────────────────────────────
  Widget _buildErrorState(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 64,
              color: Color(0xFF94A3B8),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 15,
                color: context.colors.textSecondary,
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: () => _loadNearbyTemples(forceRefresh: true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEA580C),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                  child: const Text(
                    'Retry',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                OutlinedButton(
                  onPressed: _useDemoFallbackTemples,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEA580C),
                    side: const BorderSide(color: Color(0xFFEA580C)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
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
    if (level.toLowerCase() == 'medium' || level.toLowerCase() == 'moderate')
      return const Color(0xFFF59E0B);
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
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: badgeColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            qStatus,
            style: TextStyle(
              color: badgeColor,
              fontSize: 9,
              fontWeight: FontWeight.bold,
            ),
          ),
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
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TempleDetailsScreen(temple: widget.temple),
          ),
        ),
        child: AnimatedScale(
          scale: _isHovered ? 1.02 : 1.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: Container(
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Temple Image with open status badge overlay
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(23),
                      ),
                      child: widget.temple.imageUrl.startsWith('http')
                          ? CachedNetworkImage(
                              imageUrl: widget.temple.imageUrl,
                              height: 180,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorWidget: (context, url, error) => Container(
                                height: 180,
                                width: double.infinity,
                                color: context.colors.iceBlue,
                                child: Center(
                                  child: Icon(
                                    Icons.temple_hindu_rounded,
                                    size: 40,
                                    color: context.colors.textSecondary,
                                  ),
                                ),
                              ),
                            )
                          : widget.temple.imageUrl.isNotEmpty
                          ? Image.asset(
                              widget.temple.imageUrl,
                              height: 180,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Container(
                                    height: 180,
                                    width: double.infinity,
                                    color: context.colors.iceBlue,
                                    child: Center(
                                      child: Icon(
                                        Icons.temple_hindu_rounded,
                                        size: 40,
                                        color: context.colors.textSecondary,
                                      ),
                                    ),
                                  ),
                            )
                          : Container(
                              height: 180,
                              width: double.infinity,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFFEA580C),
                                    Color(0xFF9A3412),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.temple_hindu_rounded,
                                  size: 44,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          widget.temple.status,
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 8.5,
                            fontWeight: FontWeight.bold,
                          ),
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
                          style: GoogleFonts.poppins(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: context.colors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on,
                              size: 10,
                              color: context.colors.textSecondary,
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                widget.temple.location,
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  color: context.colors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Live status / distance row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: _buildLiveQueueBadge(
                                widget.temple.queueStatus,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              widget.temple.distanceKm != null
                                  ? '${widget.temple.distanceKm!.toStringAsFixed(1)} km'
                                  : widget.temple.waitTime,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: context.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        if (widget.temple.isReferenceSchedule) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Crowd Level (Sample)',
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  color: context.colors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                widget.temple.crowdLevel,
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: _getCrowdBarColor(
                                    widget.temple.crowdLevel,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          _buildCrowdMeter(widget.temple.crowdLevel),
                        ] else ...[
                          Text(
                            widget.temple.openingHoursRaw != null
                                ? 'Hours: ${widget.temple.openingHoursRaw}'
                                : 'Hours: Not available',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              color: context.colors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.temple.phoneNumber != null
                                ? 'Phone: ${widget.temple.phoneNumber}'
                                : 'Contact: Not available',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              color: context.colors.textSecondary,
                            ),
                          ),
                        ],
                        const Spacer(),

                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: context.colors.background,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            widget.temple.isReferenceSchedule
                                ? 'Reference Schedule (Sample Only)'
                                : 'Open to view map, hours & Darshan booking',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 9,
                              color: widget.temple.isReferenceSchedule
                                  ? const Color(0xFFB45309)
                                  : const Color(0xFFEA580C),
                              fontWeight: FontWeight.w600,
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
