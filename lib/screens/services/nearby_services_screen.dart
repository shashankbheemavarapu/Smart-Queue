import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/widgets/glass_card.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/screens/services/hospital_details_screen.dart';

class NearbyServicesScreen extends StatefulWidget {
  const NearbyServicesScreen({super.key});

  @override
  State<NearbyServicesScreen> createState() => _NearbyServicesScreenState();
}

class _NearbyServicesScreenState extends State<NearbyServicesScreen> {
  final OsmPlacesService _placesService = OsmPlacesService();
  final MapController _mapController = MapController();

  bool _isLoadingLocation = true;
  bool _isLoadingPlaces = false;
  String? _errorMessage;

  Position? _currentPosition;
  List<NearbyPlace> _allPlaces = [];
  List<NearbyPlace> _filteredPlaces = [];

  String _selectedCategory = 'Hospitals';
  String _selectedSort = 'Nearest';
  String _searchQuery = '';
  Timer? _debounceTimer;
  Timer? _searchApiTimer;

  // Default camera: Chennai
  static const LatLng _defaultCenter = LatLng(13.0827, 80.2707);

  @override
  void initState() {
    super.initState();
    _determinePosition();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchApiTimer?.cancel();
    super.dispose();
  }

  Future<void> _determinePosition() async {
    setState(() {
      _isLoadingLocation = true;
      _errorMessage = null;
    });

    Position targetPos = Position(
      latitude: 13.0827,
      longitude: 80.2707,
      timestamp: DateTime.now(),
      accuracy: 10,
      altitude: 0,
      heading: 0,
      speed: 0,
      speedAccuracy: 0,
      altitudeAccuracy: 0,
      headingAccuracy: 0,
    );

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.whileInUse ||
            permission == LocationPermission.always) {
          targetPos = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
          ).timeout(const Duration(seconds: 3));
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _currentPosition = targetPos;
        _isLoadingLocation = false;
      });
      _mapController.move(
        LatLng(targetPos.latitude, targetPos.longitude),
        14.0,
      );
      await _fetchPlaces();
    }
  }

  Future<void> _fetchPlaces() async {
    if (_currentPosition == null) return;
    setState(() {
      _isLoadingPlaces = true;
      _errorMessage = null;
    });
    try {
      final places = await _placesService.getNearbyPlaces(
        position: _currentPosition!,
        categoryType: _selectedCategory,
      );
      _allPlaces = places;
      _applyFiltersAndSort();
    } catch (e) {
      if (mounted) setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _isLoadingPlaces = false);
    }
  }

  void _onSearchChanged(String query) {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() {
        _searchQuery = query;
        _applyFiltersAndSort();
      });

      // If query looks like a hospital name search, hit Nominatim too
      if (query.trim().length >= 3 && _currentPosition != null) {
        if (_searchApiTimer?.isActive ?? false) _searchApiTimer!.cancel();
        _searchApiTimer = Timer(const Duration(milliseconds: 800), () async {
          try {
            final results = await _placesService.searchPlacesByText(
              query: query,
              currentPosition: _currentPosition!,
              categoryType: _selectedCategory,
            );
            if (mounted && results.isNotEmpty) {
              setState(() {
                // Merge search results into list (deduplicate by placeId)
                final existingIds = _allPlaces.map((p) => p.placeId).toSet();
                final newOnes =
                    results.where((r) => !existingIds.contains(r.placeId));
                _allPlaces = [..._allPlaces, ...newOnes];
                _applyFiltersAndSort();
              });
            }
          } catch (_) {
            // Silence search errors — local filter still works
          }
        });
      }
    });
  }

  void _applyFiltersAndSort() {
    List<NearbyPlace> temp = List.from(_allPlaces);

    if (_searchQuery.isNotEmpty) {
      temp = temp
          .where((p) =>
              p.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              p.address.toLowerCase().contains(_searchQuery.toLowerCase()))
          .toList();
    }

    switch (_selectedSort) {
      case 'Nearest':
        temp.sort((a, b) => a.distanceInKm.compareTo(b.distanceInKm));
        break;
      case 'Highest Rated':
        temp.sort((a, b) => b.rating.compareTo(a.rating));
        break;
      case 'Open Now':
        temp = temp.where((p) => p.openNow).toList();
        break;
      case 'AI Recommended':
        temp.sort((a, b) {
          final scoreA = a.rating - (a.distanceInKm * 0.5);
          final scoreB = b.rating - (b.distanceInKm * 0.5);
          return scoreB.compareTo(scoreA);
        });
        break;
    }

    setState(() => _filteredPlaces = temp);
  }

  Future<void> _navigateNow(NearbyPlace place) async {
    final webUrl = Uri.parse(
        'https://www.openstreetmap.org/directions?from=${_currentPosition?.latitude ?? ''},${_currentPosition?.longitude ?? ''}&to=${place.latitude},${place.longitude}');
    if (await canLaunchUrl(webUrl)) {
      await launchUrl(webUrl, mode: LaunchMode.externalApplication);
    }
  }

  List<Marker> _buildMarkers() {
    return _filteredPlaces.map((p) {
      Color markerColor;
      switch (p.estimatedCrowdLevel) {
        case 'Low':
          markerColor = Colors.green;
          break;
        case 'Medium':
          markerColor = Colors.orange;
          break;
        case 'High':
          markerColor = Colors.red;
          break;
        default:
          markerColor = Colors.blue;
      }

      return Marker(
        point: LatLng(p.latitude, p.longitude),
        width: 48,
        height: 48,
        child: GestureDetector(
          onTap: () => _showServiceBottomSheet(p),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: markerColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: markerColor.withValues(alpha: 0.5),
                        blurRadius: 8)
                  ],
                ),
                child: Icon(FontAwesomeIcons.hospital,
                    color: Colors.white, size: 14),
              ),
              Container(
                width: 2,
                height: 6,
                color: markerColor,
              ),
            ],
          ),
        ),
      );
    }).toList();
  }

  void _showServiceBottomSheet(NearbyPlace p) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.3,
          maxChildSize: 0.8,
          builder: (_, controller) {
            return Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(30),
                    topRight: Radius.circular(30)),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 20)
                ],
              ),
              padding: const EdgeInsets.all(24),
              child: ListView(
                controller: controller,
                children: [
                  Center(
                    child: Container(
                        width: 50,
                        height: 5,
                        decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(10))),
                  ),
                  const SizedBox(height: 24),

                  // Place icon banner (replaces Google photo)
                  Container(
                    height: 140,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        colors: [
                          context.colors.primary.withValues(alpha: 0.8),
                          context.colors.secondary.withValues(alpha: 0.6),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Center(
                      child: FaIcon(FontAwesomeIcons.hospital,
                          size: 56, color: Colors.white.withValues(alpha: 0.9)),
                    ),
                  ),
                  const SizedBox(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(p.name,
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: p.openNow
                              ? context.colors.success.withValues(alpha: 0.1)
                              : context.colors.error.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          p.openNow ? 'Open Now' : 'Closed',
                          style: TextStyle(
                              color: p.openNow
                                  ? context.colors.success
                                  : context.colors.error,
                              fontWeight: FontWeight.bold),
                        ),
                      )
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(FontAwesomeIcons.locationDot,
                          color: context.colors.textSecondary, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(p.address,
                              style: TextStyle(
                                  color: context.colors.textSecondary))),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildStatColumn(
                          'Distance',
                          '${p.distanceInKm.toStringAsFixed(1)} km',
                          context.colors.primary),
                      _buildStatColumn('Rating', '⭐ ${p.rating}', Colors.orange),
                      _buildStatColumn(
                        'Est. Crowd',
                        p.estimatedCrowdLevel,
                        p.estimatedCrowdLevel == 'High'
                            ? context.colors.error
                            : context.colors.success,
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _navigateNow(p),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16)),
                            side: BorderSide(
                                color: context.colors.primary, width: 2),
                          ),
                          icon: Icon(FontAwesomeIcons.mapLocationDot,
                              color: context.colors.primary),
                          label: Text('Directions',
                              style: TextStyle(
                                  color: context.colors.primary,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      HospitalDetailsScreen(place: p)),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.colors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16)),
                          ),
                          icon: const Icon(FontAwesomeIcons.ticket),
                          label: const Text('Book / Join',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  )
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStatColumn(String label, String value, Color color) {
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                color: color, fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(label,
            style: TextStyle(
                color: context.colors.textSecondary, fontSize: 13)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: TextField(
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Search hospitals...',
            hintStyle: const TextStyle(fontSize: 14),
            prefixIcon:
                const Icon(FontAwesomeIcons.magnifyingGlass, size: 16),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.95),
            contentPadding: const EdgeInsets.symmetric(vertical: 0),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide.none),
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                boxShadow: [
                  BoxShadow(color: Colors.black12, blurRadius: 10)
                ]),
            child: PopupMenuButton<String>(
              icon: Icon(FontAwesomeIcons.listUl,
                  color: context.colors.primary, size: 18),
              tooltip: 'Category',
              onSelected: (val) {
                setState(() => _selectedCategory = val);
                _fetchPlaces();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'Hospitals', child: Text('Hospitals')),
                PopupMenuItem(value: 'Temples', child: Text('Temples')),
                PopupMenuItem(
                    value: 'Government Offices', child: Text('Govt Offices')),
                PopupMenuItem(
                    value: 'Restaurants', child: Text('Restaurants')),
                PopupMenuItem(
                    value: 'Bus Pass Centers',
                    child: Text('Bus Pass Centers')),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.only(right: 16),
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                boxShadow: [
                  BoxShadow(color: Colors.black12, blurRadius: 10)
                ]),
            child: PopupMenuButton<String>(
              icon: Icon(FontAwesomeIcons.sort,
                  color: context.colors.primary, size: 18),
              tooltip: 'Sort By',
              onSelected: (val) {
                setState(() {
                  _selectedSort = val;
                  _applyFiltersAndSort();
                });
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'Nearest', child: Text('Nearest')),
                PopupMenuItem(
                    value: 'Highest Rated', child: Text('Highest Rated')),
                PopupMenuItem(value: 'Open Now', child: Text('Open Now')),
                PopupMenuItem(
                    value: 'AI Recommended', child: Text('AI Recommended')),
              ],
            ),
          )
        ],
      ),
      body: Stack(
        children: [
          // ── flutter_map (OpenStreetMap tiles) ──────────────────────────────
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _defaultCenter,
              initialZoom: 12.5,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.smartqueue.app',
                maxZoom: 19,
              ),
              MarkerLayer(markers: _buildMarkers()),
            ],
          ),

          // ── Loading overlay ────────────────────────────────────────────────
          if (_isLoadingPlaces || _isLoadingLocation)
            Container(
              color: Colors.white.withValues(alpha: 0.6),
              child: const Center(child: CircularProgressIndicator()),
            ),

          // ── Error banner ───────────────────────────────────────────────────
          if (_errorMessage != null)
            Positioned(
              top: 100,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: Colors.redAccent,
                    borderRadius: BorderRadius.circular(12)),
                child: Text(_errorMessage!,
                    style: const TextStyle(color: Colors.white)),
              ),
            ),

          // ── My Location FAB ────────────────────────────────────────────────
          Positioned(
            bottom: 100,
            right: 16,
            child: FloatingActionButton(
              heroTag: 'locate',
              backgroundColor: Colors.white,
              child:
                  Icon(Icons.my_location, color: context.colors.primary),
              onPressed: () {
                if (_currentPosition != null) {
                  _mapController.move(
                    LatLng(_currentPosition!.latitude,
                        _currentPosition!.longitude),
                    15.0,
                  );
                } else {
                  _determinePosition();
                }
              },
            ),
          ),

          // ── AI Recommendation card ─────────────────────────────────────────
          if (_filteredPlaces.isNotEmpty && !_isLoadingPlaces)
            Positioned(
              bottom: 24,
              left: 16,
              right: 88,
              child: GestureDetector(
                onTap: () => _showServiceBottomSheet(_filteredPlaces.first),
                child: GlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      FaIcon(FontAwesomeIcons.lightbulb,
                          color: context.colors.warning, size: 24),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                                'Recommended: $_selectedCategory',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: context.colors.textPrimary,
                                    fontSize: 12)),
                            const SizedBox(height: 4),
                            Text(
                              '${_filteredPlaces.first.name} • ${_filteredPlaces.first.distanceInKm.toStringAsFixed(1)} km away',
                              style: TextStyle(
                                  color: context.colors.textSecondary,
                                  fontSize: 11),
                              maxLines: 2,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // ── OSM attribution ────────────────────────────────────────────────
          Positioned(
            bottom: 4,
            right: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(4)),
              child: const Text(
                '© OpenStreetMap contributors',
                style: TextStyle(fontSize: 9, color: Colors.black54),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
