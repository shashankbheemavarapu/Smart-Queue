import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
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
  final String initialCategory;
  final OsmPlacesService? placesService;

  const ServicesScreen({
    super.key,
    this.currentPosition,
    this.initialCategory = 'All',
    this.placesService,
  });

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  late final OsmPlacesService _placesService;
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  List<NearbyPlace> _results = [];
  bool _isLoading = true;
  bool _isRefreshingLive = false;
  bool _isFromCache = false;
  DateTime? _cachedAt;
  String _providerLabel = 'OpenStreetMap';
  int _lastLoadDurationMs = 0;
  String? _errorMessage;
  Position? _currentPosition;

  bool _showMap = true;
  bool _showSearchBar = false;
  String _sortBy = 'Nearest';
  int _tileErrorCount = 0;
  int _tileLayerVersion = 0;
  int _requestGeneration = 0;
  OsmRequestToken? _activeToken;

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
    _placesService = widget.placesService ?? OsmPlacesService();
    _currentPosition = widget.currentPosition;
    _selectedCategory = _categories.contains(widget.initialCategory)
        ? widget.initialCategory
        : 'All';
    _fetchServices();
  }

  @override
  void dispose() {
    _activeToken?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _mapController.dispose();
    if (widget.placesService == null) {
      _placesService.dispose();
    }
    super.dispose();
  }

  List<NearbyPlace> _sortResults(List<NearbyPlace> items) {
    final sorted = List<NearbyPlace>.from(items);
    if (_sortBy == 'Name A-Z') {
      sorted.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } else {
      sorted.sort((a, b) => a.distanceInKm.compareTo(b.distanceInKm));
    }
    return sorted;
  }

  Future<void> _fetchServices({bool forceRefresh = false}) async {
    _activeToken?.cancel();
    final token = OsmRequestToken();
    _activeToken = token;
    final reqId = ++_requestGeneration;
    final queryText = _searchController.text.trim();
    final sw = Stopwatch()..start();

    // Instant Stale-While-Revalidate cache read before any GPS/network work.
    final initialPos =
        _currentPosition ?? OsmPlacesService.defaultFallbackPosition();
    bool renderedCacheImmediately = false;
    if (queryText.isEmpty) {
      final cachedSnap = await _placesService.peekCachedNearby(
        position: initialPos,
        categoryType: _selectedCategory,
        radiusInMeters: 10000,
      );
      if (!mounted || reqId != _requestGeneration || token.isCancelled) return;
      if (cachedSnap != null && cachedSnap.places.isNotEmpty) {
        renderedCacheImmediately = true;
        setState(() {
          _results = _sortResults(cachedSnap.places);
          _isLoading = false;
          _isFromCache = true;
          _isRefreshingLive = !cachedSnap.isFresh || forceRefresh;
          _cachedAt = cachedSnap.cachedAt;
          _providerLabel = '${cachedSnap.providerName} (Cached)';
          _lastLoadDurationMs = cachedSnap.cacheLookupMs;
          _errorMessage = null;
        });
        if (cachedSnap.isFresh && !forceRefresh) {
          sw.stop();
          return;
        }
      }
    }

    if (!renderedCacheImmediately) {
      setState(() {
        _isLoading = true;
        _isRefreshingLive = false;
        _errorMessage = null;
      });
    }

    try {
      final pos =
          _currentPosition ??
          await _placesService.getCurrentOrFallbackPosition();
      if (!mounted || reqId != _requestGeneration || token.isCancelled) return;
      _currentPosition = pos;

      final List<NearbyPlace> results;
      if (queryText.isNotEmpty) {
        results = await _placesService.searchPlacesByText(
          query: queryText,
          currentPosition: pos,
          categoryType: _selectedCategory,
          forceRefresh: forceRefresh,
          cancelToken: token,
        );
      } else {
        results = await _placesService.getNearbyPlaces(
          position: pos,
          categoryType: _selectedCategory,
          radiusInMeters: 10000,
          forceRefresh: forceRefresh,
          cancelToken: token,
        );
      }
      if (!mounted || reqId != _requestGeneration || token.isCancelled) return;
      sw.stop();

      setState(() {
        _results = _sortResults(results);
        _isLoading = false;
        _isRefreshingLive = false;
        _isFromCache = _placesService.lastResultFromCache;
        _cachedAt = _placesService.lastCachedAt;
        _providerLabel = _placesService.lastProviderName;
        _lastLoadDurationMs = sw.elapsedMilliseconds;
        _errorMessage = null;
      });
    } on OsmPlacesCancelledException {
      return;
    } catch (e) {
      if (!mounted || reqId != _requestGeneration || token.isCancelled) return;
      sw.stop();
      setState(() {
        _isLoading = false;
        _isRefreshingLive = false;
        _lastLoadDurationMs = sw.elapsedMilliseconds;
        // Preserve already-rendered cached venues instead of hiding them under an error screen.
        if (!renderedCacheImmediately) {
          _errorMessage = e is OsmPlacesException
              ? e.message
              : 'Could not load nearby services. Check your connection and tap Retry.';
        }
      });
    }
  }

  Future<void> _onSearchChanged(String raw) async {
    _activeToken?.cancel();
    final token = OsmRequestToken();
    _activeToken = token;
    final reqId = ++_requestGeneration;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      await _fetchServices();
      return;
    }
    final sw = Stopwatch()..start();

    final initialPos =
        _currentPosition ?? OsmPlacesService.defaultFallbackPosition();
    final snap = await _placesService.peekCachedSearch(
      query: trimmed,
      currentPosition: initialPos,
      categoryType: _selectedCategory,
    );
    if (!mounted || reqId != _requestGeneration || token.isCancelled) return;

    final hasInstantCache = snap != null && snap.places.isNotEmpty;
    if (hasInstantCache) {
      setState(() {
        _results = snap.places;
        _isLoading = false;
        _isFromCache = true;
        _isRefreshingLive = !snap.isFresh;
        _cachedAt = snap.cachedAt;
        _providerLabel = '${snap.providerName} (Cached)';
        _lastLoadDurationMs = snap.cacheLookupMs;
        _errorMessage = null;
      });
      if (snap.isFresh) return;
    } else {
      setState(() {
        _isLoading = true;
        _isRefreshingLive = false;
        _errorMessage = null;
      });
    }

    try {
      final pos =
          _currentPosition ??
          await _placesService.getCurrentOrFallbackPosition();
      if (!mounted || reqId != _requestGeneration || token.isCancelled) return;
      _currentPosition = pos;

      final results = await _placesService.searchPlacesByTextDebounced(
        query: trimmed,
        currentPosition: pos,
        categoryType: _selectedCategory,
        cancelToken: token,
      );
      if (!mounted || reqId != _requestGeneration || token.isCancelled) return;
      if (trimmed != _searchController.text.trim()) return;
      sw.stop();

      setState(() {
        _results = _sortResults(results);
        _isLoading = false;
        _isRefreshingLive = false;
        _isFromCache = _placesService.lastResultFromCache;
        _cachedAt = _placesService.lastCachedAt;
        _providerLabel = _placesService.lastProviderName;
        _lastLoadDurationMs = sw.elapsedMilliseconds;
        _errorMessage = null;
      });
    } on OsmPlacesCancelledException {
      return;
    } catch (e) {
      if (!mounted || reqId != _requestGeneration || token.isCancelled) return;
      sw.stop();
      setState(() {
        _isLoading = false;
        _isRefreshingLive = false;
        _lastLoadDurationMs = sw.elapsedMilliseconds;
        if (!hasInstantCache) {
          _errorMessage = e is OsmPlacesException
              ? e.message
              : 'Could not complete search. Tap Retry to try again.';
        }
      });
    }
  }

  void _cycleSort() {
    setState(() {
      _sortBy = _sortBy == 'Nearest' ? 'Name A-Z' : 'Nearest';
      final copy = List<NearbyPlace>.from(_results);
      if (_sortBy == 'Name A-Z') {
        copy.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      } else {
        copy.sort((a, b) => a.distanceInKm.compareTo(b.distanceInKm));
      }
      _results = copy;
    });
  }

  void _navigateToPlace(NearbyPlace place) {
    final lowerName = place.name.toLowerCase();
    final placeCat = place.category.toLowerCase();
    final isTemple =
        lowerName.contains('temple') ||
        placeCat.contains('temple') ||
        _selectedCategory == 'Temple';
    final isRestaurant =
        lowerName.contains('restaurant') ||
        lowerName.contains('bistro') ||
        placeCat.contains('restaurant') ||
        _selectedCategory == 'Restaurant';

    final Widget destination;
    if (isTemple) {
      destination = TempleDetailsScreen(temple: _toTempleMock(place));
    } else if (isRestaurant) {
      destination = RestaurantDetailsScreen(restaurant: _toRestaurantMock(place));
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
            if (_showSearchBar) _buildSearchField(),
            if (!isDesktop) ...[
              const SizedBox(height: 10),
              _buildCategoryChips(),
              const SizedBox(height: 10),
              if (_showMap) _buildLiveMapCard(height: 175),
              if ((_isFromCache || _isRefreshingLive) &&
                  !_isLoading &&
                  _errorMessage == null)
                _buildCachedBanner(),
              Expanded(child: _buildServiceList()),
            ] else ...[
              const SizedBox(height: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 260, child: _buildDesktopFilterPanel()),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          children: [
                            if (_showMap)
                              _buildLiveMapCard(
                                height: 205,
                                horizontalMargin: 0,
                              ),
                            if ((_isFromCache || _isRefreshingLive) &&
                                !_isLoading &&
                                _errorMessage == null)
                              _buildCachedBanner(horizontalMargin: 0),
                            Expanded(child: _buildServiceList()),
                          ],
                        ),
                      ),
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

  Widget _buildSearchField() {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 6),
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        textInputAction: TextInputAction.search,
        onChanged: _onSearchChanged,
        onSubmitted: (_) => _fetchServices(forceRefresh: true),
        style: TextStyle(color: colors.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Search hospitals, temples, govt offices...',
          hintStyle: TextStyle(color: colors.textSecondary, fontSize: 13.5),
          prefixIcon: Icon(Icons.search_rounded, color: colors.primary),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _searchController.clear();
                    _fetchServices();
                  },
                )
              : null,
          filled: true,
          fillColor: colors.cardBackground,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
    );
  }

  Widget _buildLiveMapCard({
    double height = 185,
    double horizontalMargin = 24,
  }) {
    final colors = context.colors;
    final pos = _currentPosition ?? OsmPlacesService.defaultFallbackPosition();
    final center = LatLng(pos.latitude, pos.longitude);

    return Container(
      height: height,
      margin: EdgeInsets.fromLTRB(horizontalMargin, 0, horizontalMargin, 10),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: 12.8,
              ),
              children: [
                TileLayer(
                  key: ValueKey(_tileLayerVersion),
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.smartqueue.app',
                  maxZoom: 19,
                  errorTileCallback: (tile, error, stackTrace) {
                    if (!mounted) return;
                    if (_tileErrorCount < 5) {
                      setState(() => _tileErrorCount++);
                    }
                  },
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: center,
                      width: 34,
                      height: 34,
                      child: Container(
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                        ),
                        child: const Icon(
                          Icons.my_location,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                    ..._results.take(20).map(
                          (place) => Marker(
                            point: LatLng(place.latitude, place.longitude),
                            width: 32,
                            height: 32,
                            child: Tooltip(
                              message: place.name,
                              child: GestureDetector(
                                onTap: () => _navigateToPlace(place),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0EA5E9),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.location_on,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ],
            ),
            if (_tileErrorCount >= 3)
              Positioned(
                top: 8,
                left: 8,
                child: Material(
                  color: colors.cardBackground.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.layers_clear_outlined,
                          size: 14,
                          color: colors.error,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Map tiles unavailable',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () {
                            setState(() {
                              _tileErrorCount = 0;
                              _tileLayerVersion++;
                            });
                          },
                          child: Text(
                            'Retry tiles',
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(
              bottom: 8,
              left: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.cardBackground.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${_results.length} ${_isFromCache ? "cached" : "live"} markers • ${_lastLoadDurationMs}ms • $_providerLabel',
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCachedBanner({double horizontalMargin = 24}) {
    final colors = context.colors;
    final mins = _cachedAt == null
        ? null
        : DateTime.now().difference(_cachedAt!).inMinutes;
    final ageLabel = mins == null
        ? 'recently'
        : (mins <= 0 ? 'just now' : '${mins}m ago');
    final statusText = _isRefreshingLive
        ? 'Showing cached data (${_results.length} places in ${_lastLoadDurationMs}ms) • Updating live...'
        : 'Showing cached OpenStreetMap data ($ageLabel, ${_lastLoadDurationMs}ms).';
    return Container(
      margin: EdgeInsets.fromLTRB(horizontalMargin, 0, horizontalMargin, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          if (_isRefreshingLive)
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.primary,
              ),
            )
          else
            Icon(Icons.history_toggle_off, size: 17, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              statusText,
              style: TextStyle(
                fontSize: 12.5,
                color: colors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (!_isRefreshingLive)
            TextButton(
              onPressed: () => _fetchServices(forceRefresh: true),
              child: const Text('Refresh'),
            ),
        ],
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
              Tooltip(
                message: _showMap ? 'Hide map' : 'Show map',
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => _showMap = !_showMap),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _showMap
                          ? context.colors.primary.withValues(alpha: 0.14)
                          : context.colors.cardBackground,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      _showMap ? Icons.map_rounded : Icons.map_outlined,
                      color: _showMap
                          ? context.colors.primary
                          : context.colors.textPrimary,
                      size: 22,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Sort: $_sortBy',
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _cycleSort,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.colors.cardBackground,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      color: context.colors.textPrimary,
                      size: 22,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Search services',
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    setState(() => _showSearchBar = !_showSearchBar);
                    if (_showSearchBar) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _searchFocusNode.requestFocus();
                      });
                    } else if (_searchController.text.isNotEmpty) {
                      _searchController.clear();
                      _fetchServices();
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _showSearchBar
                          ? context.colors.primary.withValues(alpha: 0.14)
                          : context.colors.cardBackground,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.search_rounded,
                      color: _showSearchBar
                          ? context.colors.primary
                          : context.colors.textPrimary,
                      size: 22,
                    ),
                  ),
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
                onPressed: () => _fetchServices(forceRefresh: true),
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
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.location_searching_rounded,
                size: 44,
                color: context.colors.textSecondary,
              ),
              const SizedBox(height: 12),
              Text(
                'No $_selectedCategory found nearby.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  color: context.colors.textSecondary,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _fetchServices(forceRefresh: true),
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('Retry'),
                  ),
                  if (_selectedCategory != 'All')
                    ElevatedButton(
                      onPressed: () {
                        setState(() => _selectedCategory = 'All');
                        _fetchServices();
                      },
                      child: const Text('Show All'),
                    ),
                ],
              ),
            ],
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
    String sourceBadge = place.category;

    // Crowd Status (heuristic label when real wait data isn't seeded)
    String crowdStatus = place.estimatedCrowdLevel;
    Color crowdColor = const Color(0xFFF59E0B);

    if (place.avgWaitMinutes > 40) {
      crowdStatus = 'High Crowd';
      crowdColor = const Color(0xFFEF4444);
    } else if (place.avgWaitMinutes > 0 && place.avgWaitMinutes < 20) {
      crowdStatus = 'Low Crowd';
      crowdColor = const Color(0xFF10B981);
    }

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
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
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
                          mainAxisSize: MainAxisSize.min,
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
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.public_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'OSM Verified',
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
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
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.access_time_rounded,
                              color: Color(0xFF3B82F6),
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              place.avgWaitMinutes > 0
                                  ? '${place.avgWaitMinutes} min'
                                  : 'Live Queue',
                              style: GoogleFonts.inter(
                                color: context.colors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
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
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.category_rounded,
                              color: Color(0xFFF97316),
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              place.category,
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
                            'Category',
                            style: GoogleFonts.inter(
                              color: const Color(0xFF94A3B8),
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            sourceBadge,
                            style: GoogleFonts.poppins(
                              color: primaryColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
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
