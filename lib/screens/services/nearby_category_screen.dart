import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/widgets/booking_theater_card.dart';
import 'package:smart_queue/widgets/bms_filter_bar.dart';

class NearbyCategoryScreen extends StatefulWidget {
  final String category;
  const NearbyCategoryScreen({super.key, required this.category});

  @override
  State<NearbyCategoryScreen> createState() => _NearbyCategoryScreenState();
}

class _NearbyCategoryScreenState extends State<NearbyCategoryScreen> {
  final OsmPlacesService _placesService = OsmPlacesService();
  List<NearbyPlace> _places = [];
  bool _isLoading = true;
  Position? _currentPosition;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchPlaces();
  }

  Future<void> _fetchPlaces() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _error = 'Location services are disabled.';
          _isLoading = false;
        });
        return;
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() {
            _error = 'Location permission denied.';
            _isLoading = false;
          });
          return;
        }
      }
      Position position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      
      if (mounted) setState(() => _currentPosition = position);
      
      final places = await _placesService.getNearbyPlaces(
        position: position, 
        categoryType: widget.category,
      );
      
      if (mounted) {
        setState(() {
          _places = places;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load places: $e';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: IconThemeData(color: context.colors.primary),
        title: Text('Nearby ${widget.category}', style: TextStyle(color: context.colors.textPrimary, fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          BmsFilterBar(
            onDateSelected: (date) {
              // Can add logic to refresh data based on date
            },
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!, style: const TextStyle(color: Colors.red)))
                    : _places.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                FaIcon(FontAwesomeIcons.mapLocationDot, size: 60, color: Colors.grey[300]),
                                const SizedBox(height: 16),
                                Text('No ${widget.category.toLowerCase()} found nearby.', style: TextStyle(color: Colors.grey[500])),
                              ],
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _places.length,
                            itemBuilder: (context, index) {
                              return BookingTheaterCard(place: _places[index], currentPosition: _currentPosition);
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
