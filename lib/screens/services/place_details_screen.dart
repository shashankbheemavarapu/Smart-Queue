import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/models/place_details.dart';
import 'package:smart_queue/models/distance_info.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/screens/services/appointment_booking_screen.dart';

class PlaceDetailsScreen extends StatefulWidget {
  /// Pass the full NearbyPlace — no extra API call needed.
  final NearbyPlace place;
  const PlaceDetailsScreen({super.key, required this.place});

  @override
  State<PlaceDetailsScreen> createState() => _PlaceDetailsScreenState();
}

class _PlaceDetailsScreenState extends State<PlaceDetailsScreen> {
  final OsmPlacesService _placesService = OsmPlacesService();
  PlaceDetails? _details;
  DistanceInfo? _distance;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchDetails();
  }

  @override
  void dispose() {
    _placesService.dispose();
    super.dispose();
  }

  Future<void> _fetchDetails() async {
    try {
      final details = await _placesService.getPlaceDetails(widget.place);
      if (!mounted) return;
      setState(() => _details = details);

      try {
        final svcEnabled = await Geolocator.isLocationServiceEnabled();
        if (!mounted) return;
        if (svcEnabled) {
          final perm = await Geolocator.checkPermission();
          if (!mounted) return;
          if (perm == LocationPermission.whileInUse ||
              perm == LocationPermission.always) {
            final pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
              ),
            ).timeout(const Duration(seconds: 5));
            if (!mounted) return;
            final dist = OsmPlacesService.haversineDistanceInfo(
              pos.latitude,
              pos.longitude,
              widget.place.latitude,
              widget.place.longitude,
            );
            setState(() => _distance = dist);
          }
        }
      } catch (_) {
        if (!mounted) return;
        if (widget.place.distanceInKm > 0) {
          final d = widget.place.distanceInKm;
          final distM = (d * 1000).round();
          setState(() => _distance = DistanceInfo(
                distanceText:
                    d < 1 ? '$distM m' : '${d.toStringAsFixed(1)} km',
                distanceValue: distM,
                durationText: '${(d / 30 * 60).round()} min',
                durationValue: (d / 30 * 3600).round(),
                walkingDurationText: '${(d / 5 * 60).round()} min walk',
              ));
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Failed to load details: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _launchMaps() async {
    final url = Uri.parse(
        'https://www.openstreetmap.org/?mlat=${widget.place.latitude}&mlon=${widget.place.longitude}&zoom=16');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_errorMessage != null || _details == null) {
      return Scaffold(
          appBar: AppBar(),
          body: Center(child: Text(_errorMessage ?? 'Error loading place')));
    }

    return Scaffold(
      backgroundColor: context.colors.background,
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeaderInfo(),
                  const SizedBox(height: 24),
                  _buildActionButtons(),
                  const SizedBox(height: 24),
                  _buildDistanceInfo(),
                  const SizedBox(height: 24),
                  _buildContactInfo(),
                  const SizedBox(height: 32),
                  const Text('Location',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  _buildMiniMap(),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          )
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AppointmentBookingScreen(
                    place: PlaceDetails.fromNearbyPlace(widget.place),
                  ),
                ),
              );
            },
            icon: const Icon(FontAwesomeIcons.calendarCheck),
            label: const Text('Book Appointment via SmartQueue',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              elevation: 4,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSliverAppBar() {
    return SliverAppBar(
      expandedHeight: 220,
      pinned: true,
      backgroundColor: context.colors.primary,
      iconTheme: const IconThemeData(color: Colors.white),
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                context.colors.primary,
                context.colors.secondary.withValues(alpha: 0.7),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Center(
            child: FaIcon(FontAwesomeIcons.hospital,
                size: 72, color: Colors.white.withValues(alpha: 0.35)),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(_details!.name,
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.bold, height: 1.2)),
            ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _details!.openNow
                    ? context.colors.success.withValues(alpha: 0.1)
                    : context.colors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _details!.openNow ? 'Open Now' : 'Closed',
                style: TextStyle(
                    color: _details!.openNow
                        ? context.colors.success
                        : context.colors.error,
                    fontWeight: FontWeight.bold,
                    fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.star, color: Colors.orange[400], size: 20),
            const SizedBox(width: 4),
            Text('${_details!.rating}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 15)),
            Text(' (${_details!.userRatingsTotal} reviews)',
                style:
                    TextStyle(color: Colors.grey[600], fontSize: 14)),
            const SizedBox(width: 12),
            Container(
                width: 4,
                height: 4,
                decoration: const BoxDecoration(
                    color: Colors.grey, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Text(_details!.category,
                style: TextStyle(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 12),
        Text(_details!.address,
            style: TextStyle(
                color: Colors.grey[700], fontSize: 14, height: 1.4)),
      ],
    );
  }

  Widget _buildActionButtons() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildCircleAction(FontAwesomeIcons.diamondTurnRight, 'Directions',
            _launchMaps, context.colors.primary),
        if (_details!.phoneNumber != null)
          _buildCircleAction(FontAwesomeIcons.phone, 'Call',
              () => launchUrl(Uri.parse('tel:${_details!.phoneNumber}')),
              context.colors.primary),
        if (_details!.website != null)
          _buildCircleAction(
              FontAwesomeIcons.globe,
              'Website',
              () => launchUrl(Uri.parse(_details!.website!),
                  mode: LaunchMode.externalApplication),
              context.colors.primary),
      ],
    );
  }

  Widget _buildCircleAction(
      IconData icon, String label, VoidCallback onTap, Color color) {
    return InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.1)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 8),
          Text(label,
              style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildDistanceInfo() {
    if (_distance == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue[50],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue[100]!),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildDistanceCol(FontAwesomeIcons.car, _distance!.durationText,
              _distance!.distanceText),
          if (_distance!.walkingDurationText != null)
            _buildDistanceCol(FontAwesomeIcons.personWalking,
                _distance!.walkingDurationText!, 'Walking'),
        ],
      ),
    );
  }

  Widget _buildDistanceCol(IconData icon, String primary, String secondary) {
    return Column(
      children: [
        Icon(icon, color: Colors.blue[800], size: 24),
        const SizedBox(height: 8),
        Text(primary,
            style: TextStyle(
                color: Colors.blue[900],
                fontWeight: FontWeight.bold,
                fontSize: 16)),
        Text(secondary,
            style: TextStyle(color: Colors.blue[700], fontSize: 12)),
      ],
    );
  }

  Widget _buildContactInfo() {
    return Column(
      children: [
        if (_details!.phoneNumber != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.phone, color: Colors.grey),
            title: Text(_details!.phoneNumber!),
          ),
        if (_details!.website != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.language, color: Colors.grey),
            title: Text(_details!.website!,
                overflow: TextOverflow.ellipsis),
          ),
      ],
    );
  }

  Widget _buildMiniMap() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 200,
        child: FlutterMap(
          options: MapOptions(
            initialCenter:
                LatLng(widget.place.latitude, widget.place.longitude),
            initialZoom: 15,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.none, // Static mini-map
            ),
          ),
          children: [
            TileLayer(
              urlTemplate:
                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.smartqueue.app',
              maxZoom: 19,
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: LatLng(
                      widget.place.latitude, widget.place.longitude),
                  width: 42,
                  height: 42,
                  child: Container(
                    decoration: BoxDecoration(
                      color: context.colors.primary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                            color: context.colors.primary
                                .withValues(alpha: 0.5),
                            blurRadius: 10)
                      ],
                    ),
                    child: const Icon(FontAwesomeIcons.hospital,
                        color: Colors.white, size: 18),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
