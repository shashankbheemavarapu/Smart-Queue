import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/models/restaurant_mock.dart';
import 'package:smart_queue/models/temple_booking_mock.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/screens/services/hospital_details_screen.dart';
import 'package:smart_queue/screens/services/place_details_screen.dart';
import 'package:smart_queue/screens/services/restaurant_details_screen.dart';
import 'package:smart_queue/screens/services/temple_details_screen.dart';
import 'package:smart_queue/theme/app_colors.dart';

class SearchResultsScreen extends StatefulWidget {
  final String initialQuery;
  final Position? currentPosition;

  const SearchResultsScreen({
    super.key,
    this.initialQuery = '',
    this.currentPosition,
  });

  @override
  State<SearchResultsScreen> createState() => _SearchResultsScreenState();
}

class _SearchResultsScreenState extends State<SearchResultsScreen> {
  final OsmPlacesService _placesService = OsmPlacesService();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  List<NearbyPlace> _results = [];
  bool _isLoading = false;
  bool _isFromCache = false;
  DateTime? _cachedAt;
  String? _errorMessage;
  Position? _currentPosition;

  String _selectedCategory = 'All';

  final List<String> _categories = [
    'All',
    'Hospitals',
    'Temples',
    'Banks',
    'Restaurants',
    'Gov Offices',
    'Clinics',
  ];

  final List<Map<String, dynamic>> _recentSearches = [
    {'title': 'Apollo Hospital', 'icon': FontAwesomeIcons.clockRotateLeft},
    {'title': 'Tirupati Temple', 'icon': FontAwesomeIcons.clockRotateLeft},
    {'title': 'SBI Bank near me', 'icon': FontAwesomeIcons.clockRotateLeft},
    {'title': 'Government office', 'icon': FontAwesomeIcons.clockRotateLeft},
  ];

  @override
  void initState() {
    super.initState();
    _searchController.text = widget.initialQuery;
    _currentPosition = widget.currentPosition;

    if (widget.initialQuery.isNotEmpty) {
      _performSearch(widget.initialQuery);
    }

    _searchController.addListener(() {
      if (_searchController.text.isEmpty && _results.isNotEmpty) {
        setState(() {
          _results = [];
          _errorMessage = null;
        });
      }
    });

    // Automatically focus the search bar
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.initialQuery.isEmpty) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  OsmRequestToken? _activeToken;

  @override
  void dispose() {
    _activeToken?.cancel();
    _placesService.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _performSearch(String query) async {
    if (query.trim().isEmpty) return;

    _activeToken?.cancel();
    final token = OsmRequestToken();
    _activeToken = token;

    final pos = _currentPosition ?? OsmPlacesService.defaultFallbackPosition();
    final snap = await _placesService.peekCachedSearch(
      query: query,
      currentPosition: pos,
      categoryType: _selectedCategory,
    );
    if (!mounted || token.isCancelled) return;

    final hasInstantCache = snap != null && snap.places.isNotEmpty;
    if (hasInstantCache) {
      final cachedFiltered = _selectedCategory == 'All'
          ? snap.places
          : snap.places.where(_matchesSelectedCategory).toList();
      setState(() {
        _results = cachedFiltered;
        _isLoading = false;
        _isFromCache = true;
        _cachedAt = snap.cachedAt;
        _errorMessage = null;
      });
      if (snap.isFresh) return;
    } else {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final resolvedPos =
          _currentPosition ??
          await _placesService.getCurrentOrFallbackPosition();
      if (!mounted || token.isCancelled) return;
      _currentPosition = resolvedPos;

      final results = await _placesService.searchPlacesByTextDebounced(
        query: query,
        currentPosition: resolvedPos,
        categoryType: _selectedCategory,
        cancelToken: token,
      );
      if (!mounted || token.isCancelled) return;

      final filtered = _selectedCategory == 'All'
          ? results
          : results.where(_matchesSelectedCategory).toList();

      setState(() {
        _results = filtered;
        _isLoading = false;
        _isFromCache = _placesService.lastResultFromCache;
        _cachedAt = _placesService.lastCachedAt;
        if (filtered.isEmpty) {
          _errorMessage = 'No $_selectedCategory results found for "$query"';
        }
      });
    } on OsmPlacesCancelledException {
      return;
    } catch (e) {
      if (!mounted || token.isCancelled) return;
      setState(() {
        _isLoading = false;
        if (!hasInstantCache) {
          _errorMessage = e is OsmPlacesException
              ? e.message
              : 'Unable to reach map servers. Check your connection and tap Retry.';
        }
      });
    }
  }

  bool _matchesSelectedCategory(NearbyPlace place) {
    if (_selectedCategory == 'All') return true;
    final cat = place.category.toLowerCase();
    final name = place.name.toLowerCase();
    switch (_selectedCategory) {
      case 'Hospitals':
        return cat.contains('hospital') || name.contains('hospital');
      case 'Temples':
        return cat.contains('temple') || name.contains('temple');
      case 'Banks':
        return cat.contains('bank') || name.contains('bank');
      case 'Restaurants':
        return cat.contains('restaurant') ||
            cat.contains('dining') ||
            name.contains('restaurant') ||
            name.contains('bistro');
      case 'Gov Offices':
        return cat.contains('gov') ||
            cat.contains('office') ||
            name.contains('gov') ||
            name.contains('office');
      case 'Clinics':
        return cat.contains('clinic') || name.contains('clinic');
      default:
        return true;
    }
  }

  String _detectResultType(NearbyPlace place) {
    final cat = place.category.toLowerCase();
    final name = place.name.toLowerCase();
    if (cat.contains('temple') ||
        name.contains('temple') ||
        _selectedCategory == 'Temples') {
      return 'temple';
    }
    if (cat.contains('restaurant') ||
        cat.contains('dining') ||
        name.contains('restaurant') ||
        name.contains('bistro') ||
        _selectedCategory == 'Restaurants') {
      return 'restaurant';
    }
    if (cat.contains('gov') ||
        cat.contains('office') ||
        cat.contains('bank') ||
        _selectedCategory == 'Gov Offices' ||
        _selectedCategory == 'Banks') {
      return 'place';
    }
    return 'hospital';
  }

  TempleBookingMock _toTempleMock(NearbyPlace place) {
    final lowerName = place.name.toLowerCase();
    for (final t in mockTemples) {
      if (t.name.toLowerCase().contains(lowerName) ||
          lowerName.contains(t.name.toLowerCase())) {
        return t;
      }
    }
    return TempleBookingMock(
      id: place.placeId,
      name: place.name,
      location: place.address,
      imageUrl: place.imageUrl ?? 'assets/images/tirumala.png',
      status: place.openNow ? 'OPEN NOW' : 'CLOSED',
      queueStatus: place.avgWaitMinutes < 20
          ? 'Low Crowd'
          : (place.avgWaitMinutes > 40 ? 'Heavy Crowd' : 'Moderate Crowd'),
      waitTime: '${place.avgWaitMinutes} min',
      crowdLevel: place.estimatedCrowdLevel,
      bestTime: '6:00 AM – 8:30 AM',
      bestDay: 'Tuesday',
      slotsLeft: '250',
      nextSlot: '11:00 AM',
      bookingType: 'Darshan Booking',
      rating: place.rating,
      openingTime: '5:00 AM',
      suprabhathamTime: '4:30 AM',
      closingTime: '10:00 PM',
      freeDarshanWait: '${place.avgWaitMinutes + 15} min',
      specialEntryWait: '${place.avgWaitMinutes} min',
      specialEntryPrice: '₹200',
      vipDarshanWait: '10 min',
      vipDarshanPrice: '₹500',
      sevaAvailable: true,
      forecastMorning: 0.5,
      forecastAfternoon: 0.6,
      forecastEvening: 0.4,
      forecastNight: 0.2,
      facilities: const ['Parking', 'Drinking Water', 'Wheelchair Access'],
    );
  }

  RestaurantMock _toRestaurantMock(NearbyPlace place) {
    final lowerName = place.name.toLowerCase();
    for (final r in mockRestaurants) {
      if (r.name.toLowerCase().contains(lowerName) ||
          lowerName.contains(r.name.toLowerCase())) {
        return r;
      }
    }
    return RestaurantMock(
      id: place.placeId,
      name: place.name,
      cuisine: 'Multi-Cuisine • Dining',
      location: place.address,
      distanceKm: place.distanceInKm,
      rating: place.rating,
      imageUrl:
          place.imageUrl ??
          'https://images.unsplash.com/photo-1517248135467-4c7edcad34c4?q=80&w=400&auto=format&fit=crop',
      status: place.openNow ? 'OPEN NOW' : 'CLOSED',
      queueStatus: place.avgWaitMinutes < 20
          ? 'Tables Available'
          : (place.avgWaitMinutes > 40 ? 'Heavy Crowd' : 'Moderate Crowd'),
      waitTimeMinutes: place.avgWaitMinutes,
      preOrderAvailable: true,
      openingTime: '11:00 AM',
      lunchTimings: '12:00 PM – 3:30 PM',
      dinnerTimings: '7:00 PM – 11:00 PM',
      twoSeaterStatus: 'Available',
      fourSeaterStatus: '${place.avgWaitMinutes} min wait',
      familyTableStatus: '${place.avgWaitMinutes + 10} min wait',
      partyHallStatus: 'Reservation Only',
      forecastLunch: 0.5,
      forecastEvening: 0.4,
      forecastDinner: 0.7,
      forecastLateNight: 0.3,
      facilities: const ['Parking', 'AC Dining', 'UPI Accepted'],
      starters: const [],
      mainCourse: const [],
      desserts: const [],
      beverages: const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isQueryEmpty = _searchController.text.isEmpty;
    final bool isDesktop = context.isDesktop;

    return Scaffold(
      backgroundColor: context.colors.background,
      body: SafeArea(
        child: ResponsiveCenter(
          maxWidth: 1200,
          applyHorizontalPadding: false,
          child: isDesktop
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: SizedBox(
                          width: 260,
                          child: _buildDesktopFilterPanel(),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          children: [
                            _buildCustomAppBar(),
                            Expanded(
                              child: isQueryEmpty
                                  ? _buildEmptyState()
                                  : _buildSearchResults(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    _buildCustomAppBar(),
                    _buildCategoryChips(),
                    Expanded(
                      child: isQueryEmpty
                          ? _buildEmptyState()
                          : _buildSearchResults(),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildDesktopFilterPanel() {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.filter_list_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Filter by Category',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: _categories.map((category) {
              final isSelected = category == _selectedCategory;
              return MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    setState(() => _selectedCategory = category);
                    if (_searchController.text.trim().isNotEmpty) {
                      _performSearch(_searchController.text);
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF0EA5E9)
                          : colors.background,
                      borderRadius: BorderRadius.circular(24),
                      border: isSelected
                          ? null
                          : Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Text(
                      category,
                      style: GoogleFonts.inter(
                        color: isSelected ? Colors.white : colors.textSecondary,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomAppBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Row(
        children: [
          // Back Button
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              height: 48,
              width: 48,
              decoration: BoxDecoration(
                color: context.colors.cardBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: context.colors.textPrimary,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Search Field
          Expanded(
            child: Container(
              height: 52,
              decoration: BoxDecoration(
                color: context.colors.cardBackground,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: const Color(0xFF3B82F6),
                  width: 2,
                ), // Blue border
              ),
              child: Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 16, right: 8),
                    child: Icon(
                      Icons.search,
                      color: Color(0xFF3B82F6),
                      size: 22,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _performSearch,
                      onChanged: (val) {
                        if (val.trim().length >= 3) {
                          _performSearch(val);
                        }
                        setState(() {});
                      },
                      style: GoogleFonts.inter(
                        color: context.colors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search hospitals, temples, banks...',
                        hintStyle: GoogleFonts.inter(
                          color: context.colors.textSecondary,
                          fontSize: 14,
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Icon(
                          Icons.close_rounded,
                          color: Color(0xFF64748B),
                          size: 20,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: _categories.map((category) {
          final isSelected = category == _selectedCategory;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                setState(() => _selectedCategory = category);
                if (_searchController.text.trim().isNotEmpty) {
                  _performSearch(_searchController.text);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF0EA5E9)
                      : context.colors.cardBackground,
                  borderRadius: BorderRadius.circular(24),
                  border: isSelected
                      ? null
                      : Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Text(
                  category,
                  style: GoogleFonts.inter(
                    color: isSelected
                        ? Colors.white
                        : context.colors.textSecondary,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recent Searches',
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: context.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          ..._recentSearches.map(
            (search) => _buildRecentSearchTile(
              search['title'] as String,
              search['icon'] as IconData,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            'Popular Services',
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: context.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 12,
            children: _categories.skip(1).map((category) {
              // Skip "All"
              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  setState(() => _selectedCategory = category);
                  _searchController.text = category;
                  _performSearch(category);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.cardBackground,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Theme.of(context).dividerColor),
                  ),
                  child: Text(
                    category,
                    style: GoogleFonts.inter(
                      color: context.colors.textSecondary,
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentSearchTile(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GestureDetector(
        onTap: () {
          _searchController.text = title;
          _performSearch(title);
        },
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                color: Color(0xFFE0E7FF),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: const Color(0xFF3B82F6), size: 16),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.inter(
                  color: context.colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Icon(
              CupertinoIcons.arrow_up_right,
              color: Color(0xFF94A3B8),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF3B82F6)),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: context.colors.error,
              ),
              const SizedBox(height: 14),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  color: context.colors.textSecondary,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: () => _performSearch(_searchController.text),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        if (_isFromCache)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: context.colors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.history_toggle_off,
                    size: 16, color: context.colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Showing cached search data'
                    '${_cachedAt != null ? " (${DateTime.now().difference(_cachedAt!).inMinutes <= 0 ? "just now" : "${DateTime.now().difference(_cachedAt!).inMinutes}m ago"})" : ""}.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.colors.textPrimary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _performSearch(_searchController.text),
                  child: const Text('Refresh'),
                ),
              ],
            ),
          ),
        Expanded(
          child: DesktopScrollbar(
            child: ResponsiveGrid.builder(
              shrinkWrap: false,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              maxCrossAxisExtent: context.isMobile ? 600 : 460,
              mainAxisExtent: 98,
              crossAxisSpacing: 16,
              mainAxisSpacing: 12,
              itemCount: _results.length,
              itemBuilder: (context, index) {
                return _buildResultCard(_results[index]);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResultCard(NearbyPlace place) {
    // Determine visuals based on category
    Color iconBgColor = const Color(0xFFEFF6FF);
    Color iconColor = const Color(0xFF3B82F6);
    IconData iconData = FontAwesomeIcons.hospital;

    // Simulate other categories if needed
    if (place.name.toLowerCase().contains('temple')) {
      iconBgColor = const Color(0xFFFFF7ED);
      iconColor = const Color(0xFFF97316);
      iconData = FontAwesomeIcons.vihara;
    } else if (place.name.toLowerCase().contains('bank')) {
      iconBgColor = const Color(0xFFF5F3FF);
      iconColor = const Color(0xFF8B5CF6);
      iconData = FontAwesomeIcons.buildingColumns;
    }

    // Determine crowd pill
    Color pillBg;
    Color pillText;
    String crowdLevel = 'Medium';

    if (place.avgWaitMinutes < 20) {
      crowdLevel = 'Low';
      pillBg = const Color(0xFFDCFCE7);
      pillText = const Color(0xFF16A34A);
    } else if (place.avgWaitMinutes > 40) {
      crowdLevel = 'High';
      pillBg = const Color(0xFFFEE2E2);
      pillText = const Color(0xFFEF4444);
    } else {
      pillBg = const Color(0xFFFEF3C7);
      pillText = const Color(0xFFD97706);
    }

    // Format to title case
    final String formattedCrowd = crowdLevel;

    return ResponsiveHoverCard(
      borderRadius: BorderRadius.circular(20),
      child: Container(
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
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            final resultType = _detectResultType(place);
            final Widget destination;
            if (resultType == 'temple') {
              destination = TempleDetailsScreen(temple: _toTempleMock(place));
            } else if (resultType == 'restaurant') {
              destination = RestaurantDetailsScreen(restaurant: _toRestaurantMock(place));
            } else if (resultType == 'place') {
              destination = PlaceDetailsScreen(place: place);
            } else {
              destination = HospitalDetailsScreen(place: place);
            }
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => destination),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Icon
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: iconBgColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(iconData, color: iconColor, size: 20),
                ),
                const SizedBox(width: 16),
                  // Titles
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          place.name,
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: context.colors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${place.category} • ${place.distanceInKm.toStringAsFixed(1)} km',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w500,
                            fontSize: 13,
                            color: context.colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Trailing metrics
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          formattedCrowd,
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                            color: pillText,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${place.avgWaitMinutes} min',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: context.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
