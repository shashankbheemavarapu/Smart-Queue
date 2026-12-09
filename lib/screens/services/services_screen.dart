import 'package:flutter/material.dart';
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

class ServicesScreen extends StatefulWidget {
  final Position? currentPosition;

  const ServicesScreen({super.key, this.currentPosition});

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  final OsmPlacesService _placesService = OsmPlacesService();

  List<NearbyPlace> _results = [];
  bool _isLoading = true;
  String? _errorMessage;
  Position? _currentPosition;

  String _selectedCategory = 'All';

  final List<String> _categories = [
    'All',
    'Hospital',
    'Temple',
    'Govt Office',
    'Restaurant',
  ];

  @override
  void initState() {
    super.initState();
    _currentPosition = widget.currentPosition;
    _fetchServices();
  }

  @override
  void dispose() {
    _placesService.dispose();
    super.dispose();
  }

  Future<void> _fetchServices() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final pos =
          _currentPosition ??
          await _placesService.getCurrentOrFallbackPosition();
      _currentPosition = pos;

      final results = await _placesService.getNearbyPlaces(
        position: pos,
        categoryType: _selectedCategory,
        radiusInMeters: 10000,
      );

      if (mounted) {
        setState(() {
          _results = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e is OsmPlacesException
              ? e.message
              : 'Could not load nearby services. Check your connection and tap Retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.isDesktop;

    return SafeArea(
      bottom: false,
      child: ResponsiveCenter(
        maxWidth: 1200,
        applyHorizontalPadding: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            if (!isDesktop) ...[
              const SizedBox(height: 16),
              _buildCategoryChips(),
              const SizedBox(height: 16),
              Expanded(child: _buildServiceList()),
            ] else ...[
              const SizedBox(height: 16),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 260, child: _buildDesktopFilterPanel()),
                      const SizedBox(width: 24),
                      Expanded(child: _buildServiceList()),
                    ],
                  ),
                ),
              ),
            ],
          ],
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
              Icon(Icons.tune_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Categories',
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
                    _fetchServices();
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

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              'Find the right\nservice for you',
              style: GoogleFonts.poppins(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: context.colors.textPrimary,
                height: 1.2,
              ),
            ),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.colors.cardBackground,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.tune_rounded,
                  color: context.colors.textPrimary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.colors.cardBackground,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.search_rounded,
                  color: context.colors.textPrimary,
                  size: 24,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          // Filter chip
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(right: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFE0E7FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.tune_rounded,
              color: Color(0xFF3B82F6),
              size: 20,
            ),
          ),
          // Categories
          ..._categories.map((category) {
            final isSelected = category == _selectedCategory;
            return Padding(
              padding: const EdgeInsets.only(right: 12),
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _selectedCategory = category;
                  });
                  _fetchServices();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF0EA5E9)
                        : context.colors.cardBackground,
                    borderRadius: BorderRadius.circular(30),
                    border: isSelected
                        ? null
                        : Border.all(color: Theme.of(context).dividerColor),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: const Color(
                                0xFF0EA5E9,
                              ).withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : [],
                  ),
                  child: Text(
                    category,
                    style: GoogleFonts.inter(
                      color: isSelected
                          ? Colors.white
                          : context.colors.textSecondary,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildServiceList() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF0EA5E9)),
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
                onPressed: _fetchServices,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_results.isEmpty) {
      return Center(
        child: Text(
          'No $_selectedCategory found nearby.',
          style: GoogleFonts.inter(
            color: const Color(0xFF64748B),
            fontSize: 15,
          ),
        ),
      );
    }

    return DesktopScrollbar(
      child: ResponsiveGrid.builder(
        shrinkWrap: false,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          context.isDesktop ? 0 : 24,
          8,
          context.isDesktop ? 0 : 24,
          context.isMobile ? 120 : 32,
        ),
        maxCrossAxisExtent: context.isMobile ? 600 : 420,
        mainAxisExtent: 415,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        itemCount: _results.length,
        itemBuilder: (context, index) {
          return _buildServiceCard(_results[index]);
        },
      ),
    );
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

  Widget _buildServiceCard(NearbyPlace place) {
    // Determine category based styling
    bool isTemple =
        place.name.toLowerCase().contains('temple') ||
        place.category.toLowerCase().contains('temple') ||
        _selectedCategory == 'Temple';
    bool isRestaurant =
        place.name.toLowerCase().contains('restaurant') ||
        place.name.toLowerCase().contains('bistro') ||
        place.category.toLowerCase().contains('restaurant') ||
        _selectedCategory == 'Restaurant';

    // Theme Colors
    Color primaryColor = isTemple
        ? const Color(0xFF9333EA)
        : (isRestaurant ? const Color(0xFFF97316) : const Color(0xFF2563EB));
    Color primaryLight = isTemple
        ? const Color(0xFFF3E8FF)
        : (isRestaurant ? const Color(0xFFFFF7ED) : const Color(0xFFEFF6FF));
    IconData categoryIcon = isTemple
        ? FontAwesomeIcons.vihara
        : (isRestaurant ? FontAwesomeIcons.utensils : FontAwesomeIcons.plus);
    String priceText = isTemple ? 'Free' : (isRestaurant ? '₹450' : '₹300');

    // Crowd Status
    String crowdStatus = 'Moderate';
    Color crowdColor = const Color(0xFFF59E0B);

    if (place.avgWaitMinutes > 40) {
      crowdStatus = 'High Crowd';
      crowdColor = const Color(0xFFEF4444);
    } else if (place.avgWaitMinutes < 20) {
      crowdStatus = 'Low Crowd';
      crowdColor = const Color(0xFF10B981);
    }

    int peopleInQueue = place.avgWaitMinutes * 2; // Mock calculation

    return ResponsiveHoverCard(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        margin: EdgeInsets.zero,
        decoration: BoxDecoration(
          color: context.colors.cardBackground,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Background placeholder circle
            Positioned(
              right: -20,
              bottom: 20,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(context).dividerColor,
                    width: 4,
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.image_outlined,
                    color: Theme.of(context).dividerColor,
                    size: 64,
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Badges
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: primaryLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: FaIcon(
                          categoryIcon,
                          color: primaryColor,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.cardBackground,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFF22C55E)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Color(0xFF22C55E),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Open',
                              style: GoogleFonts.inter(
                                color: const Color(0xFF16A34A),
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0EA5E9),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.psychology_alt_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'AI Pick',
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Title and Address
                  Text(
                    place.name,
                    style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: context.colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.location_on,
                        color: context.colors.textSecondary,
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          place.address,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: context.colors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Metrics Row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.cardBackground,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.access_time_rounded,
                              color: Color(0xFF3B82F6),
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${place.avgWaitMinutes} min',
                              style: GoogleFonts.inter(
                                color: context.colors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.cardBackground,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.people_alt_rounded,
                              color: Color(0xFFF97316),
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$peopleInQueue in queue',
                              style: GoogleFonts.inter(
                                color: context.colors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // Crowd Status Pill
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: context.colors.cardBackground,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: crowdColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: crowdColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          crowdStatus,
                          style: GoogleFonts.inter(
                            color: crowdColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Spacer(),

                  // Pricing and Distance Row
                  Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Starting from',
                            style: GoogleFonts.inter(
                              color: const Color(0xFF94A3B8),
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            priceText,
                            style: GoogleFonts.poppins(
                              color: primaryColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 22,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.background,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${place.distanceInKm.toStringAsFixed(1)} km',
                          style: GoogleFonts.inter(
                            color: context.colors.textSecondary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Join Queue Button
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        final Widget destination;
                        final placeCat = place.category.toLowerCase();
                        if (isTemple) {
                          destination = TempleDetailsScreen(
                            temple: _toTempleMock(place),
                          );
                        } else if (isRestaurant) {
                          destination = RestaurantDetailsScreen(
                            restaurant: _toRestaurantMock(place),
                          );
                        } else if (placeCat.contains('gov') ||
                            placeCat.contains('office') ||
                            placeCat.contains('bank') ||
                            _selectedCategory == 'Govt Office') {
                          destination = PlaceDetailsScreen(place: place);
                        } else {
                          destination = HospitalDetailsScreen(place: place);
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => destination),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: primaryColor,
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: primaryColor.withValues(alpha: 0.3),
                              blurRadius: 15,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Join Queue',
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
