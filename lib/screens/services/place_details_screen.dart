import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/models/place_details.dart';
import 'package:smart_queue/models/distance_info.dart';
import 'package:smart_queue/services/api_service.dart';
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
  bool _isBookmarked = false;
  String? _errorMessage;
  String _selectedCivicService = 'General Civic Desk';

  static const Map<String, List<String>> _civicServiceChecklists = {
    'General Civic Desk': [
      'Original Government Photo ID (Aadhaar / Voter ID / PAN)',
      'Application Reference Slip or Appointment Confirmation',
    ],
    'RTO / Driving License': [
      'Original Aadhaar / Address Proof & Age Proof',
      'Form 1A Medical Certificate (if applicable)',
      'Parivahan Application Number & Fee Receipt',
    ],
    'Passport / Verification': [
      'Passport Appointment Receipt (ARN)',
      'Original Photo ID & Address Proof',
      'Birth / Education Proof (Original + Self-attested copy)',
    ],
    'Revenue / Certificate Desk': [
      'Original Photo ID & Residence Proof',
      'Signed Affidavit / Supporting Certificate Application',
    ],
  };

  bool get _isGovtOrTransitOffice {
    final c = widget.place.category.toLowerCase();
    return c.contains('govt') || c.contains('government') || c.contains('bus');
  }

  IconData get _categoryIcon {
    final c = widget.place.category.toLowerCase();
    if (c.contains('govt') || c.contains('government')) {
      return FontAwesomeIcons.landmark;
    }
    if (c.contains('bus')) return FontAwesomeIcons.bus;
    if (c.contains('temple') || c.contains('worship')) {
      return FontAwesomeIcons.gopuram;
    }
    if (c.contains('restaurant') || c.contains('dining')) {
      return FontAwesomeIcons.utensils;
    }
    return FontAwesomeIcons.hospital;
  }

  @override
  void initState() {
    super.initState();
    _fetchDetails();
    _loadBookmarkState();
  }

  Future<void> _loadBookmarkState() async {
    if (Firebase.apps.isEmpty) return;
    try {
      final saved = await ApiService.getSavedServices();
      if (!mounted) return;
      final isSaved = saved.any(
        (item) => item['placeId'] == widget.place.placeId,
      );
      setState(() => _isBookmarked = isSaved);
    } catch (_) {}
  }

  Future<void> _toggleBookmark() async {
    final nextVal = !_isBookmarked;
    setState(() => _isBookmarked = nextVal);
    try {
      await ApiService.toggleSavedPlace(widget.place, save: nextVal);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextVal ? 'Saved to favourites.' : 'Removed from favourites.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBookmarked = !nextVal);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save favourite: $e'),
          backgroundColor: context.colors.error,
        ),
      );
    }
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

      // Compute immediate distance if cached on NearbyPlace before resolving cached GPS.
      if (widget.place.distanceInKm > 0) {
        final d = widget.place.distanceInKm;
        final distM = (d * 1000).round();
        setState(
          () => _distance = DistanceInfo(
            distanceText: d < 1 ? '$distM m' : '${d.toStringAsFixed(1)} km',
            distanceValue: distM,
            durationText: '${(d / 30 * 60).round()} min',
            durationValue: (d / 30 * 3600).round(),
            walkingDurationText: '${(d / 5 * 60).round()} min walk',
          ),
        );
      }

      final pos = await _placesService.getCurrentOrFallbackPosition();
      if (!mounted) return;
      final dist = OsmPlacesService.haversineDistanceInfo(
        pos.latitude,
        pos.longitude,
        widget.place.latitude,
        widget.place.longitude,
      );
      setState(() => _distance = dist);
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
      'https://www.openstreetmap.org/?mlat=${widget.place.latitude}&mlon=${widget.place.longitude}&zoom=16',
    );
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
        body: Center(child: Text(_errorMessage ?? 'Error loading place')),
      );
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
                  if (_isGovtOrTransitOffice) ...[
                    const SizedBox(height: 24),
                    _buildCivicServiceSelector(),
                  ],
                  const SizedBox(height: 24),
                  _buildContactInfo(),
                  const SizedBox(height: 32),
                  const Text(
                    'Location',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  _buildMiniMap(),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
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
                    serviceType: _isGovtOrTransitOffice
                        ? _selectedCivicService
                        : null,
                    documentChecklist: _isGovtOrTransitOffice
                        ? _civicServiceChecklists[_selectedCivicService]
                        : null,
                  ),
                ),
              );
            },
            icon: const Icon(FontAwesomeIcons.calendarCheck),
            label: const Text(
              'Book Appointment via SmartQueue',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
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
      actions: [
        IconButton(
          onPressed: _toggleBookmark,
          tooltip: 'Save Favourite',
          icon: Icon(
            _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
            color: Colors.white,
          ),
        ),
      ],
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
            child: FaIcon(
              _categoryIcon,
              size: 72,
              color: Colors.white.withValues(alpha: 0.35),
            ),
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
              child: Text(
                _details!.name,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  height: 1.2,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: !_details!.hasVerifiedHours
                    ? Colors.grey.withValues(alpha: 0.14)
                    : (_details!.openNow
                          ? context.colors.success.withValues(alpha: 0.1)
                          : context.colors.error.withValues(alpha: 0.1)),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                !_details!.hasVerifiedHours
                    ? 'Hours N/A'
                    : (_details!.openNow ? 'Open Now' : 'Closed'),
                style: TextStyle(
                  color: !_details!.hasVerifiedHours
                      ? context.colors.textSecondary
                      : (_details!.openNow
                            ? context.colors.success
                            : context.colors.error),
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.star, color: Colors.orange[400], size: 20),
            const SizedBox(width: 4),
            Text(
              _details!.rating > 0
                  ? _details!.rating.toStringAsFixed(1)
                  : 'OSM',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            Text(
              _details!.userRatingsTotal > 0
                  ? ' (${_details!.userRatingsTotal} reviews)'
                  : ' (OpenStreetMap)',
              style: TextStyle(color: Colors.grey[600], fontSize: 14),
            ),
            const SizedBox(width: 12),
            Container(
              width: 4,
              height: 4,
              decoration: const BoxDecoration(
                color: Colors.grey,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _details!.category,
              style: TextStyle(
                color: context.colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          _details!.address,
          style: TextStyle(color: Colors.grey[700], fontSize: 14, height: 1.4),
        ),
      ],
    );
  }

  Widget _buildActionButtons() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildCircleAction(
          FontAwesomeIcons.diamondTurnRight,
          'Directions',
          _launchMaps,
          context.colors.primary,
        ),
        if (_details!.phoneNumber != null)
          _buildCircleAction(
            FontAwesomeIcons.phone,
            'Call',
            () => launchUrl(Uri.parse('tel:${_details!.phoneNumber}')),
            context.colors.primary,
          ),
        if (_details!.website != null)
          _buildCircleAction(
            FontAwesomeIcons.globe,
            'Website',
            () => launchUrl(
              Uri.parse(_details!.website!),
              mode: LaunchMode.externalApplication,
            ),
            context.colors.primary,
          ),
      ],
    );
  }

  Widget _buildCircleAction(
    IconData icon,
    String label,
    VoidCallback onTap,
    Color color,
  ) {
    return InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.1),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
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
          _buildDistanceCol(
            FontAwesomeIcons.car,
            _distance!.durationText,
            _distance!.distanceText,
          ),
          if (_distance!.walkingDurationText != null)
            _buildDistanceCol(
              FontAwesomeIcons.personWalking,
              _distance!.walkingDurationText!,
              'Walking',
            ),
        ],
      ),
    );
  }

  Widget _buildDistanceCol(IconData icon, String primary, String secondary) {
    return Column(
      children: [
        Icon(icon, color: Colors.blue[800], size: 24),
        const SizedBox(height: 8),
        Text(
          primary,
          style: TextStyle(
            color: Colors.blue[900],
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        Text(
          secondary,
          style: TextStyle(color: Colors.blue[700], fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildCivicServiceSelector() {
    final docs =
        _civicServiceChecklists[_selectedCivicService] ?? const <String>[];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Select Service Desk & Checklist',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: context.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _civicServiceChecklists.keys.map((svc) {
              final selected = _selectedCivicService == svc;
              return ChoiceChip(
                label: Text(svc),
                selected: selected,
                onSelected: (_) => setState(() => _selectedCivicService = svc),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Text(
            'Required Documents',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: context.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          ...docs.map(
            (doc) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 16,
                    color: context.colors.success,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      doc,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.colors.textSecondary,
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

  Widget _buildContactInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.access_time, color: Colors.grey),
          title: Text(_details!.openingHours ?? 'Opening hours: Not available'),
          subtitle: Text(
            _details!.hasVerifiedHours
                ? 'Verified from OpenStreetMap'
                : 'Unverified schedule',
            style: const TextStyle(fontSize: 11),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.phone, color: Colors.grey),
          title: Text(_details!.phoneNumber ?? 'Phone: Not available'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.language, color: Colors.grey),
          title: Text(
            _details!.website ?? 'Website: Not available',
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (_details!.description != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _details!.description!,
              style: TextStyle(
                fontSize: 13,
                color: context.colors.textSecondary,
                height: 1.4,
              ),
            ),
          ),
        if (_details!.facilities.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _details!.facilities
                .map(
                  (f) => Chip(
                    label: Text(f, style: const TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                  ),
                )
                .toList(),
          ),
        ],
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
            initialCenter: LatLng(
              widget.place.latitude,
              widget.place.longitude,
            ),
            initialZoom: 15,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.none, // Static mini-map
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.smartqueue.app',
              maxZoom: 19,
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: LatLng(widget.place.latitude, widget.place.longitude),
                  width: 42,
                  height: 42,
                  child: Container(
                    decoration: BoxDecoration(
                      color: context.colors.primary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: context.colors.primary.withValues(alpha: 0.5),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: FaIcon(_categoryIcon, color: Colors.white, size: 18),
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
