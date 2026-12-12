import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/screens/services/hospital_details_screen.dart';
import 'package:smart_queue/screens/search/search_results_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';

class NearbyHospitalsScreen extends StatefulWidget {
  const NearbyHospitalsScreen({super.key});

  @override
  State<NearbyHospitalsScreen> createState() => _NearbyHospitalsScreenState();
}

typedef _FilterType = String;

class _NearbyHospitalsScreenState extends State<NearbyHospitalsScreen>
    with SingleTickerProviderStateMixin {
  final OsmPlacesService _placesService = OsmPlacesService();
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  Position? _currentPosition;
  List<NearbyPlace> _allHospitals = [];
  List<NearbyPlace> _filteredHospitals = [];

  bool _isLoadingLocation = true;
  bool _isLoadingHospitals = false;
  bool _isFromCache = false;
  DateTime? _cachedAt;
  double _searchRadiusMeters = 12000;
  int _tileErrorCount = 0;
  int _tileLayerVersion = 0;
  String? _errorMessage;
  bool _showMap = true;

  _FilterType _activeFilter = 'Nearest';
  static const List<_FilterType> _filters = [
    'Nearest',
    'Open Now',
    'Highest Rated',
  ];

  Timer? _searchDebounce;
  String _latestSearchQuery = '';
  OsmRequestToken? _activeToken;
  int _lastLoadDurationMs = 0;
  bool _isRefreshingLive = false;

  late AnimationController _animController;
  late Animation<double> _slideAnim;

  static const LatLng _defaultCenter = LatLng(13.0827, 80.2707);

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _slideAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
    _animController.forward();
    _determinePosition();
  }

  @override
  void dispose() {
    _activeToken?.cancel();
    _placesService.dispose();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    _animController.dispose();
    super.dispose();
  }

  Future<void> _determinePosition({bool forceRefresh = false}) async {
    setState(() => _isLoadingLocation = true);
    final sw = Stopwatch()..start();
    // Instant cache display using last known/default position before GPS settles.
    final fallbackPos = OsmPlacesService.defaultFallbackPosition();
    final earlySnap = await _placesService.peekCachedNearby(
      position: fallbackPos,
      categoryType: 'Hospitals',
      radiusInMeters: _searchRadiusMeters,
    );
    if (mounted && earlySnap != null && earlySnap.places.isNotEmpty) {
      setState(() {
        _currentPosition = fallbackPos;
        _isLoadingLocation = false;
        _allHospitals = earlySnap.places;
        _isFromCache = true;
        _isRefreshingLive = true;
        _cachedAt = earlySnap.cachedAt;
        _lastLoadDurationMs = earlySnap.cacheLookupMs;
        _applyFilter();
      });
    }

    final pos = await _placesService.getCurrentOrFallbackPosition(
      forceRefresh: forceRefresh,
    );
    sw.stop();

    if (mounted) {
      setState(() {
        _currentPosition = pos;
        _isLoadingLocation = false;
        _errorMessage = null;
      });
      _mapController.move(LatLng(pos.latitude, pos.longitude), 13.5);
      await _fetchHospitals(forceRefresh: forceRefresh);
    }
  }

  Future<void> _fetchHospitals({bool forceRefresh = false}) async {
    if (_currentPosition == null) return;
    _activeToken?.cancel();
    final token = OsmRequestToken();
    _activeToken = token;
    final sw = Stopwatch()..start();

    final hasExistingCache = _allHospitals.isNotEmpty && _isFromCache;
    setState(() {
      if (!hasExistingCache) {
        _isLoadingHospitals = true;
      } else {
        _isRefreshingLive = true;
      }
      _errorMessage = null;
    });
    try {
      final results = await _placesService.getNearbyPlaces(
        position: _currentPosition!,
        categoryType: 'Hospitals',
        radiusInMeters: _searchRadiusMeters,
        forceRefresh: forceRefresh,
        cancelToken: token,
      );
      if (!mounted || token.isCancelled) return;
      sw.stop();
      setState(() {
        _allHospitals = results;
        _isFromCache = _placesService.lastResultFromCache;
        _isRefreshingLive = false;
        _cachedAt = _placesService.lastCachedAt;
        _lastLoadDurationMs = sw.elapsedMilliseconds;
        _applyFilter();
      });
    } on OsmPlacesCancelledException {
      return;
    } catch (e) {
      if (!mounted || token.isCancelled) return;
      sw.stop();
      setState(() {
        _lastLoadDurationMs = sw.elapsedMilliseconds;
        _isRefreshingLive = false;
        if (!hasExistingCache) {
          _errorMessage = e is OsmPlacesException
              ? e.message
              : 'Could not load nearby hospitals. Please tap Retry.';
        }
      });
    } finally {
      if (mounted && !token.isCancelled) {
        setState(() => _isLoadingHospitals = false);
      }
    }
  }

  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      setState(_applyFilter);
    });
  }

  void _onSearchSubmitted(String query) {
    if (query.trim().isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SearchResultsScreen(
            initialQuery: query,
            currentPosition: _currentPosition,
          ),
        ),
      );
    }
  }

  void _applyFilter() {
    List<NearbyPlace> temp = List.from(_allHospitals);
    final q = _searchController.text.toLowerCase();
    if (q.isNotEmpty) {
      temp = temp
          .where(
            (h) =>
                h.name.toLowerCase().contains(q) ||
                h.address.toLowerCase().contains(q),
          )
          .toList();
    }
    switch (_activeFilter) {
      case 'Nearest':
        temp.sort((a, b) => a.distanceInKm.compareTo(b.distanceInKm));
        break;
      case 'Open Now':
        temp = temp.where((h) => !h.hasVerifiedHours || h.openNow).toList();
        temp.sort((a, b) {
          final aVerified = a.hasVerifiedHours && a.openNow ? 1 : 0;
          final bVerified = b.hasVerifiedHours && b.openNow ? 1 : 0;
          if (bVerified != aVerified) return bVerified.compareTo(aVerified);
          return a.distanceInKm.compareTo(b.distanceInKm);
        });
        break;
      case 'Highest Rated':
        temp.sort((a, b) {
          final aRated = a.hasVerifiedRating ? 1 : 0;
          final bRated = b.hasVerifiedRating ? 1 : 0;
          if (bRated != aRated) return bRated.compareTo(aRated);
          final ratingCmp = b.rating.compareTo(a.rating);
          if (ratingCmp != 0) return ratingCmp;
          return a.distanceInKm.compareTo(b.distanceInKm);
        });
        break;
    }
    _filteredHospitals = temp;
  }

  Future<void> _navigateTo(NearbyPlace h) async {
    final url = Uri.parse(
      'https://www.openstreetmap.org/directions?to=${h.latitude},${h.longitude}',
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  void _focusOnHospital(NearbyPlace h) {
    _mapController.move(LatLng(h.latitude, h.longitude), 15.5);
    if (!_showMap) setState(() => _showMap = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      body: Column(
        children: [
          _buildHeader(),
          _buildFilterRow(),
          if (_showMap) _buildMapSection(),
          if (_isFromCache && !_isLoadingHospitals && _errorMessage == null)
            _buildCachedBanner(),
          Expanded(child: _buildHospitalList()),
        ],
      ),
    );
  }

  // ── Premium Header ──────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [context.colors.primary, const Color(0xFF00D1FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: context.colors.primary.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            children: [
              // Top row: back + title + map toggle
              Row(
                children: [
                  _iconBtn(
                    Icons.arrow_back_ios_new_rounded,
                    () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Nearby Hospitals',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.2,
                          ),
                        ),
                        if (_currentPosition != null)
                          Text(
                            '${_filteredHospitals.length} hospitals found',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Map toggle
                  GestureDetector(
                    onTap: () => setState(() => _showMap = !_showMap),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _showMap
                                ? FontAwesomeIcons.list
                                : FontAwesomeIcons.map,
                            color: Colors.white,
                            size: 13,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _showMap ? 'List' : 'Map',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Search bar
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Autocomplete<NearbyPlace>(
                  optionsBuilder: (TextEditingValue textEditingValue) async {
                    _latestSearchQuery = textEditingValue.text;
                    final currentQuery = textEditingValue.text;
                    _searchController.text = currentQuery;

                    _onSearchChanged(currentQuery);
                    if (currentQuery.trim().length < 3) {
                      return const Iterable<NearbyPlace>.empty();
                    }

                    // Debounce to prevent Nominatim rate-limiting
                    await Future.delayed(const Duration(milliseconds: 1000));
                    if (_latestSearchQuery != currentQuery) {
                      return const Iterable<NearbyPlace>.empty(); // Aborted
                    }

                    final pos =
                        _currentPosition ??
                        Position(
                          latitude: 13.0827,
                          longitude: 80.2707,
                          timestamp: DateTime.now(),
                          accuracy: 0,
                          altitude: 0,
                          altitudeAccuracy: 0,
                          heading: 0,
                          headingAccuracy: 0,
                          speed: 0,
                          speedAccuracy: 0,
                        );
                    try {
                      return await _placesService.searchPlacesByText(
                        query: textEditingValue.text,
                        currentPosition: pos,
                      );
                    } catch (_) {
                      return const Iterable<NearbyPlace>.empty();
                    }
                  },
                  displayStringForOption: (NearbyPlace option) => option.name,
                  onSelected: (NearbyPlace selection) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => HospitalDetailsScreen(place: selection),
                      ),
                    );
                  },
                  fieldViewBuilder:
                      (
                        context,
                        textEditingController,
                        focusNode,
                        onFieldSubmitted,
                      ) {
                        return TextField(
                          controller: textEditingController,
                          focusNode: focusNode,
                          textInputAction: TextInputAction.search,
                          onSubmitted: _onSearchSubmitted,
                          decoration: InputDecoration(
                            hintText: 'Search hospital name or area...',
                            hintStyle: TextStyle(
                              color: context.colors.textSecondary,
                              fontSize: 14,
                            ),
                            prefixIcon: Icon(
                              FontAwesomeIcons.magnifyingGlass,
                              size: 15,
                              color: context.colors.primary,
                            ),
                            suffixIcon: textEditingController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      textEditingController.clear();
                                      _searchController.clear();
                                      _onSearchChanged('');
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                          ),
                        );
                      },
                  optionsViewBuilder: (context, onSelected, options) {
                    return Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        elevation: 8.0,
                        borderRadius: BorderRadius.circular(20),
                        color: Colors.white,
                        child: Container(
                          width: MediaQuery.of(context).size.width - 32,
                          constraints: const BoxConstraints(maxHeight: 280),
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shrinkWrap: true,
                            itemCount: options.length,
                            itemBuilder: (BuildContext context, int index) {
                              final option = options.elementAt(index);
                              return ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: context.colors.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: FaIcon(
                                    FontAwesomeIcons.hospital,
                                    color: context.colors.primary,
                                    size: 16,
                                  ),
                                ),
                                title: Text(
                                  option.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: context.colors.textPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  option.address,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.colors.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Text(
                                  '${option.distanceInKm.toStringAsFixed(1)} km',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: context.colors.primary,
                                  ),
                                ),
                                onTap: () => onSelected(option),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }

  // ── Filter chips ────────────────────────────────────────────────────────────
  Widget _buildFilterRow() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: _filters.map((f) {
          final isActive = _activeFilter == f;
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _activeFilter = f;
                  _applyFilter();
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isActive
                      ? context.colors.primary
                      : context.colors.primary.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: context.colors.primary.withValues(
                              alpha: 0.35,
                            ),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : [],
                ),
                child: Text(
                  f,
                  style: TextStyle(
                    color: isActive ? Colors.white : context.colors.primary,
                    fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Map section ─────────────────────────────────────────────────────────────
  Widget _buildMapSection() {
    return SizeTransition(
      sizeFactor: _showMap
          ? const AlwaysStoppedAnimation(1.0)
          : const AlwaysStoppedAnimation(0.0),
      child: Container(
        height: 220,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: Colors.black.withValues(alpha: 0.06),
              width: 1,
            ),
          ),
        ),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: const MapOptions(
                initialCenter: _defaultCenter,
                initialZoom: 13.0,
              ),
              children: [
                TileLayer(
                  key: ValueKey(_tileLayerVersion),
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.smartqueue.app',
                  maxZoom: 19,
                  errorTileCallback: (tile, error, stackTrace) {
                    if (mounted && _tileErrorCount < 5) {
                      setState(() => _tileErrorCount++);
                    }
                  },
                ),
                const RichAttributionWidget(
                  attributions: [],
                  showFlutterMapAttribution: false,
                ),
                // User location marker
                if (_currentPosition != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: LatLng(
                          _currentPosition!.latitude,
                          _currentPosition!.longitude,
                        ),
                        width: 44,
                        height: 44,
                        child: Container(
                          decoration: BoxDecoration(
                            color: context.colors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: context.colors.primary.withValues(
                                  alpha: 0.5,
                                ),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.my_location,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                      ..._filteredHospitals.map((h) {
                        final crowdColor = h.estimatedCrowdLevel == 'Low'
                            ? const Color(0xFF10B981)
                            : h.estimatedCrowdLevel == 'Medium'
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFFEF4444);
                        return Marker(
                          point: LatLng(h.latitude, h.longitude),
                          width: 40,
                          height: 48,
                          child: GestureDetector(
                            onTap: () => _showHospitalSheet(h),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: crowdColor,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: crowdColor.withValues(
                                          alpha: 0.5,
                                        ),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    FontAwesomeIcons.hospital,
                                    color: Colors.white,
                                    size: 13,
                                  ),
                                ),
                                Container(
                                  width: 2,
                                  height: 5,
                                  color: crowdColor,
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
              ],
            ),
            // Locate me button
            Positioned(
              top: 12,
              right: 12,
              child: GestureDetector(
                onTap: () {
                  if (_currentPosition != null) {
                    _mapController.move(
                      LatLng(
                        _currentPosition!.latitude,
                        _currentPosition!.longitude,
                      ),
                      14,
                    );
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.my_location,
                    color: context.colors.primary,
                    size: 18,
                  ),
                ),
              ),
            ),
            if (_tileErrorCount >= 3)
              Positioned(
                top: 12,
                left: 12,
                child: Material(
                  color: context.colors.cardBackground.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.layers_clear_outlined,
                          size: 14,
                          color: context.colors.error,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Map tiles unavailable',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => setState(() {
                            _tileErrorCount = 0;
                            _tileLayerVersion++;
                          }),
                          child: Text(
                            'Retry tiles',
                            style: TextStyle(
                              fontSize: 11,
                              color: context.colors.primary,
                              fontWeight: FontWeight.bold,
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
      ),
    );
  }

  Widget _buildCachedBanner() {
    final colors = context.colors;
    final mins = _cachedAt == null
        ? null
        : DateTime.now().difference(_cachedAt!).inMinutes;
    final ageLabel = mins == null
        ? 'recently'
        : (mins <= 0 ? 'just now' : '${mins}m ago');
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.history_toggle_off, size: 17, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _isRefreshingLive
                  ? 'Showing cached data (${_allHospitals.length} in ${_lastLoadDurationMs}ms) • Updating live...'
                  : 'Showing cached OpenStreetMap data ($ageLabel, ${_lastLoadDurationMs}ms).',
              style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
            ),
          ),
          if (!_isRefreshingLive)
            TextButton(
              onPressed: () => _fetchHospitals(forceRefresh: true),
              child: const Text('Refresh'),
            ),
        ],
      ),
    );
  }

  // ── Hospital list ────────────────────────────────────────────────────────────
  Widget _buildHospitalList() {
    if (_isLoadingLocation || _isLoadingHospitals) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: context.colors.primary),
            const SizedBox(height: 16),
            Text(
              _isLoadingLocation
                  ? 'Getting your location...'
                  : 'Finding nearby hospitals...',
              style: TextStyle(
                color: context.colors.textSecondary,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                FontAwesomeIcons.triangleExclamation,
                size: 48,
                color: context.colors.error,
              ),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.colors.textSecondary),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  if (_currentPosition == null) {
                    _determinePosition(forceRefresh: true);
                  } else {
                    _fetchHospitals(forceRefresh: true);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_filteredHospitals.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                FontAwesomeIcons.hospital,
                size: 52,
                color: Colors.grey[300],
              ),
              const SizedBox(height: 16),
              Text(
                'No hospitals found within ${(_searchRadiusMeters / 1000).round()} km',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.colors.textSecondary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Try adjusting your filter or expanding the search radius.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.colors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (_searchRadiusMeters < 25000)
                    ElevatedButton(
                      onPressed: () {
                        setState(() => _searchRadiusMeters = 25000);
                        _fetchHospitals(forceRefresh: true);
                      },
                      child: const Text('Expand to 25 km'),
                    ),
                  if (_activeFilter != 'Nearest' ||
                      _searchController.text.isNotEmpty)
                    OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _activeFilter = 'Nearest';
                          _searchController.clear();
                          _applyFilter();
                        });
                      },
                      child: const Text('Reset Filters'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 0.15),
        end: Offset.zero,
      ).animate(_slideAnim),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        itemCount: _filteredHospitals.length,
        itemBuilder: (context, index) {
          return _buildHospitalCard(_filteredHospitals[index], index);
        },
      ),
    );
  }

  // ── Hospital card ────────────────────────────────────────────────────────────
  Widget _buildHospitalCard(NearbyPlace h, int index) {
    final crowdColor = h.estimatedCrowdLevel == 'Low'
        ? const Color(0xFF10B981)
        : h.estimatedCrowdLevel == 'Medium'
        ? const Color(0xFFF59E0B)
        : const Color(0xFFEF4444);

    final driveMins = (h.distanceInKm / 30 * 60).round();
    final driveText = driveMins < 1 ? '< 1 min' : '$driveMins min drive';

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 300 + index * 60),
      curve: Curves.easeOutCubic,
      builder: (context, val, child) => Opacity(
        opacity: val,
        child: Transform.translate(
          offset: Offset(0, 20 * (1 - val)),
          child: child,
        ),
      ),
      child: GestureDetector(
        onTap: () => _focusOnHospital(h),
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              // ── Image / icon banner ────────────────────────────────────────
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                child: Container(
                  height: 110,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        context.colors.primary.withValues(alpha: 0.75),
                        const Color(0xFF00D1FF).withValues(alpha: 0.6),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Stack(
                    children: [
                      if (h.imageUrl != null)
                        Positioned.fill(
                          child: CachedNetworkImage(
                            imageUrl: h.imageUrl!,
                            fit: BoxFit.cover,
                          ),
                        )
                      else
                        Center(
                          child: FaIcon(
                            FontAwesomeIcons.hospital,
                            size: 44,
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                      // Open/Closed badge
                      Positioned(
                        top: 12,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: !h.hasVerifiedHours
                                ? const Color(0xFF64748B)
                                : (h.openNow
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFEF4444)),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                !h.hasVerifiedHours
                                    ? Icons.schedule
                                    : (h.openNow
                                          ? Icons.check_circle
                                          : Icons.cancel),
                                color: Colors.white,
                                size: 12,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                !h.hasVerifiedHours
                                    ? 'Hours N/A'
                                    : (h.openNow ? 'Open' : 'Closed'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Rating / verification badge
                      Positioned(
                        bottom: 10,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                h.hasVerifiedRating
                                    ? Icons.star
                                    : Icons.verified_outlined,
                                color: h.hasVerifiedRating
                                    ? const Color(0xFFF59E0B)
                                    : const Color(0xFF2563EB),
                                size: 13,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                h.hasVerifiedRating
                                    ? h.rating.toStringAsFixed(1)
                                    : 'OSM Verified',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              if (h.userRatingsTotal > 0)
                                Text(
                                  ' (${h.userRatingsTotal})',
                                  style: TextStyle(
                                    color: context.colors.textSecondary,
                                    fontSize: 10,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      // Crowd badge
                      Positioned(
                        bottom: 10,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: crowdColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: crowdColor.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            '${h.estimatedCrowdLevel} Crowd',
                            style: TextStyle(
                              color: crowdColor,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Info section ───────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        letterSpacing: 0.1,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(
                          FontAwesomeIcons.locationDot,
                          size: 11,
                          color: context.colors.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            h.address,
                            style: TextStyle(
                              color: context.colors.textSecondary,
                              fontSize: 12,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Distance + time badges
                    Row(
                      children: [
                        _infoBadge(
                          FontAwesomeIcons.route,
                          '${h.distanceInKm.toStringAsFixed(1)} km',
                          const Color(0xFF3B82F6),
                        ),
                        const SizedBox(width: 8),
                        _infoBadge(
                          FontAwesomeIcons.car,
                          driveText,
                          const Color(0xFFF59E0B),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Action buttons
                    Row(
                      children: [
                        // Navigate
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _navigateTo(h),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              side: BorderSide(
                                color: context.colors.primary,
                                width: 1.5,
                              ),
                            ),
                            icon: Icon(
                              FontAwesomeIcons.mapLocationDot,
                              size: 14,
                              color: context.colors.primary,
                            ),
                            label: Text(
                              'Navigate',
                              style: TextStyle(
                                color: context.colors.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Book
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => HospitalDetailsScreen(place: h),
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.colors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              elevation: 3,
                              shadowColor: context.colors.primary.withValues(
                                alpha: 0.4,
                              ),
                            ),
                            icon: const Icon(
                              FontAwesomeIcons.calendarCheck,
                              size: 13,
                            ),
                            label: const Text(
                              'Book Appointment',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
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
  }

  Widget _infoBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // ── Quick bottom sheet on map tap ────────────────────────────────────────────
  void _showHospitalSheet(NearbyPlace h) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              h.name,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 6),
            Text(
              h.address,
              style: TextStyle(
                color: context.colors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _sheetStat(
                  'Distance',
                  '${h.distanceInKm.toStringAsFixed(1)} km',
                  context.colors.primary,
                ),
                _sheetStat('Rating', '⭐ ${h.rating}', const Color(0xFFF59E0B)),
                _sheetStat(
                  'Crowd',
                  h.estimatedCrowdLevel,
                  h.estimatedCrowdLevel == 'High'
                      ? context.colors.error
                      : context.colors.success,
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => HospitalDetailsScreen(place: h),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(FontAwesomeIcons.calendarCheck, size: 14),
                label: const Text(
                  'Book Appointment',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetStat(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(color: context.colors.textSecondary, fontSize: 12),
        ),
      ],
    );
  }
}
