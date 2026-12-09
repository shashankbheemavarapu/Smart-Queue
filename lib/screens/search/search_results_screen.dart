import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/screens/services/hospital_details_screen.dart';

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
  String? _errorMessage;
  Position? _currentPosition;
  
  String _selectedCategory = 'All';

  final List<String> _categories = [
    'All', 'Hospitals', 'Temples', 'Banks', 'Restaurants', 'Gov Offices', 'Clinics'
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

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _performSearch(String query) async {
    if (query.trim().isEmpty) return;
    
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final pos = _currentPosition ?? 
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

      final results = await _placesService.searchPlacesByText(
        query: query,
        currentPosition: pos,
      );

      if (mounted) {
        setState(() {
          _results = results;
          _isLoading = false;
          if (results.isEmpty) {
            _errorMessage = 'No hospitals found for "$query"';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Error searching: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isQueryEmpty = _searchController.text.isEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      body: SafeArea(
        child: Column(
          children: [
            _buildCustomAppBar(),
            if (isQueryEmpty) _buildCategoryChips(),
            Expanded(
              child: isQueryEmpty 
                  ? _buildEmptyState() 
                  : _buildSearchResults(),
            ),
          ],
        ),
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
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Color(0xFF0F172A),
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
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: const Color(0xFF3B82F6), width: 2), // Blue border
              ),
              child: Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 16, right: 8),
                    child: Icon(Icons.search, color: Color(0xFF3B82F6), size: 22),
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
                        color: const Color(0xFF0F172A),
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search hospitals, temples, banks...',
                        hintStyle: GoogleFonts.inter(
                          color: const Color(0xFF94A3B8),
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
                        child: Icon(Icons.close_rounded, color: Color(0xFF64748B), size: 20),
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
              onTap: () => setState(() => _selectedCategory = category),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF0EA5E9) : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: isSelected ? null : Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  category,
                  style: GoogleFonts.inter(
                    color: isSelected ? Colors.white : const Color(0xFF64748B),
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
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 16),
          ..._recentSearches.map((search) => _buildRecentSearchTile(search['title'] as String, search['icon'] as IconData)),
          const SizedBox(height: 32),
          Text(
            'Popular Services',
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 12,
            children: _categories.skip(1).map((category) { // Skip "All"
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  category,
                  style: GoogleFonts.inter(
                    color: const Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                    fontSize: 13,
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
                  color: const Color(0xFF1E293B),
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Icon(CupertinoIcons.arrow_up_right, color: Color(0xFF94A3B8), size: 18),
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
        child: Text(
          _errorMessage!,
          style: GoogleFonts.inter(
            color: const Color(0xFF64748B),
            fontSize: 15,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        return _buildResultCard(_results[index]);
      },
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

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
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
             Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => HospitalDetailsScreen(place: place),
              ),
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
                          color: const Color(0xFF0F172A),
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
                          color: const Color(0xFF94A3B8),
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
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                        color: const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
