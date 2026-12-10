class NearbyPlace {
  final String placeId;  // composite OSM id e.g. "node/12345"
  final String? osmId;
  final String? osmType; // 'node' | 'way' | 'relation'
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final double rating;
  final int userRatingsTotal;
  final bool openNow;
  final String category;
  final String? imageUrl;
  final int avgWaitMinutes;
  double distanceInKm;

  NearbyPlace({
    required this.placeId,
    this.osmId,
    this.osmType,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.rating,
    required this.userRatingsTotal,
    required this.openNow,
    required this.category,
    this.imageUrl,
    this.avgWaitMinutes = 15,
    this.distanceInKm = 0.0,
  });

  /// Parse an Overpass API element (node/way/relation with center).
  factory NearbyPlace.fromOverpassJson(
      Map<String, dynamic> json, String categoryType) {
    final tags = json['tags'] as Map<String, dynamic>? ?? {};

    // For ways/relations Overpass returns a `center` object
    double lat;
    double lon;
    if (json['type'] == 'node') {
      lat = (json['lat'] as num).toDouble();
      lon = (json['lon'] as num).toDouble();
    } else {
      lat = (json['center']?['lat'] as num? ?? 0).toDouble();
      lon = (json['center']?['lon'] as num? ?? 0).toDouble();
    }

    final id = json['id']?.toString() ?? '';
    final type = json['type']?.toString() ?? 'node';

    final name = tags['name'] ?? tags['name:en'] ?? tags['operator'] ?? 'Unknown';
    if (name == 'Unknown' || lat == 0.0) {
      throw Exception('Invalid OSM element — skipping');
    }

    // Build address from OSM tags
    final addressParts = <String>[
      if (tags['addr:housenumber'] != null && tags['addr:street'] != null)
        '${tags['addr:housenumber']} ${tags['addr:street']}',
      if (tags['addr:suburb'] != null) tags['addr:suburb'],
      if (tags['addr:city'] != null) tags['addr:city'],
      if (tags['addr:state'] != null) tags['addr:state'],
    ];
    final address = addressParts.isNotEmpty
        ? addressParts.join(', ')
        : tags['addr:full'] ?? 'Address unavailable';

    // OSM does not provide crowd ratings; avoid inventing fake star scores.
    final double rating =
        double.tryParse(tags['stars']?.toString() ?? '') ?? 0.0;
    const int ratingsTotal = 0;

    // opening_hours tag: we just default to open unless explicitly closed
    final bool openNow = _isOpenNow(tags['opening_hours']);

    final resolvedCategory = categoryType == 'All'
        ? _inferCategoryFromTags(tags)
        : categoryType;

    return NearbyPlace(
      placeId: '$type/$id',
      osmId: id,
      osmType: type,
      name: name,
      address: address,
      latitude: lat,
      longitude: lon,
      rating: rating,
      userRatingsTotal: ratingsTotal,
      openNow: openNow,
      category: resolvedCategory,
      imageUrl: null,
      avgWaitMinutes: 0,
    );
  }

  static String _inferCategoryFromTags(Map<String, dynamic> tags) {
    final amenity = tags['amenity']?.toString().toLowerCase() ?? '';
    if (amenity == 'hospital' ||
        amenity == 'clinic' ||
        tags['healthcare'] != null) {
      return 'Hospital';
    }
    if (amenity == 'place_of_worship') return 'Temple';
    if (amenity == 'restaurant' ||
        amenity == 'cafe' ||
        amenity == 'fast_food') {
      return 'Restaurant';
    }
    if (amenity == 'bank') return 'Bank';
    return 'Govt Office';
  }

  /// Parse a Nominatim search result.
  factory NearbyPlace.fromNominatimJson(
      Map<String, dynamic> json, String categoryType) {
    final lat = double.tryParse(json['lat']?.toString() ?? '') ?? 0.0;
    final lon = double.tryParse(json['lon']?.toString() ?? '') ?? 0.0;
    final name = json['name']?.toString().isNotEmpty == true
        ? json['name']
        : json['display_name']?.toString().split(',').first ?? 'Unknown';

    if (lat == 0.0 || name == 'Unknown') {
      throw Exception('Invalid Nominatim result — skipping');
    }

    return NearbyPlace(
      placeId: 'nominatim/${json['osm_id'] ?? json['place_id']}',
      osmId: json['osm_id']?.toString(),
      osmType: _nominatimType(json['osm_type']),
      name: name,
      address: json['display_name'] ?? 'Address unavailable',
      latitude: lat,
      longitude: lon,
      rating: 0.0, // Nominatim has no ratings
      userRatingsTotal: 0,
      openNow: true,
      category: categoryType,
      imageUrl: null,
      avgWaitMinutes: 0,
    );
  }

  /// Parse a Photon GeoJSON feature (real OpenStreetMap POI).
  factory NearbyPlace.fromPhotonJson(
      Map<String, dynamic> feature, String categoryType) {
    final geometry = feature['geometry'] as Map<String, dynamic>? ?? const {};
    final coords = geometry['coordinates'] as List<dynamic>? ?? const [];
    final lon = coords.isNotEmpty ? (coords[0] as num?)?.toDouble() ?? 0.0 : 0.0;
    final lat = coords.length > 1 ? (coords[1] as num?)?.toDouble() ?? 0.0 : 0.0;

    final props = feature['properties'] as Map<String, dynamic>? ?? const {};
    final name = props['name']?.toString().trim() ?? '';
    if (name.isEmpty || (lat == 0.0 && lon == 0.0)) {
      throw Exception('Invalid Photon feature — skipping');
    }

    final osmType = _nominatimType(props['osm_type']);
    final osmId = props['osm_id']?.toString() ?? '';
    final placeId = osmId.isNotEmpty ? '$osmType/$osmId' : 'photon/$name';

    final streetLine = [
      props['housenumber']?.toString().trim(),
      props['street']?.toString().trim(),
    ].whereType<String>().where((s) => s.isNotEmpty).join(' ');

    final addressParts = <String>[
      if (streetLine.isNotEmpty) streetLine,
      if ((props['district']?.toString().trim() ?? '').isNotEmpty)
        props['district'].toString().trim()
      else if ((props['locality']?.toString().trim() ?? '').isNotEmpty)
        props['locality'].toString().trim(),
      if ((props['city']?.toString().trim() ?? '').isNotEmpty)
        props['city'].toString().trim(),
      if ((props['state']?.toString().trim() ?? '').isNotEmpty)
        props['state'].toString().trim(),
    ];

    final resolvedAddress = addressParts.isNotEmpty
        ? addressParts.join(', ')
        : (props['country']?.toString().trim().isNotEmpty == true
            ? props['country'].toString().trim()
            : 'OpenStreetMap location');

    final osmKey = props['osm_key']?.toString().toLowerCase() ?? '';
    final osmVal = props['osm_value']?.toString().toLowerCase() ?? '';
    final inferredCategory = categoryType == 'All'
        ? _inferCategoryFromTags({osmKey: osmVal, 'amenity': osmVal})
        : categoryType;

    return NearbyPlace(
      placeId: placeId,
      osmId: osmId.isNotEmpty ? osmId : null,
      osmType: osmType,
      name: name,
      address: resolvedAddress,
      latitude: lat,
      longitude: lon,
      rating: 0.0,
      userRatingsTotal: 0,
      openNow: true,
      category: inferredCategory,
      imageUrl: null,
      avgWaitMinutes: 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'placeId': placeId,
        'osmId': osmId,
        'osmType': osmType,
        'name': name,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
        'rating': rating,
        'userRatingsTotal': userRatingsTotal,
        'openNow': openNow,
        'category': category,
        'imageUrl': imageUrl,
        'avgWaitMinutes': avgWaitMinutes,
        'distanceInKm': distanceInKm,
      };

  factory NearbyPlace.fromJson(Map<String, dynamic> json) => NearbyPlace(
        placeId: json['placeId']?.toString() ?? '',
        osmId: json['osmId']?.toString(),
        osmType: json['osmType']?.toString(),
        name: json['name']?.toString() ?? 'Unknown',
        address: json['address']?.toString() ?? 'Address unavailable',
        latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
        longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
        rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
        userRatingsTotal: (json['userRatingsTotal'] as num?)?.toInt() ?? 0,
        openNow: json['openNow'] as bool? ?? true,
        category: json['category']?.toString() ?? 'Service',
        imageUrl: json['imageUrl']?.toString(),
        avgWaitMinutes: (json['avgWaitMinutes'] as num?)?.toInt() ?? 0,
        distanceInKm: (json['distanceInKm'] as num?)?.toDouble() ?? 0.0,
      );

  // ─── Helpers ───────────────────────────────────────────────────────────────

  static String _nominatimType(dynamic t) {
    if (t == 'N') return 'node';
    if (t == 'W') return 'way';
    if (t == 'R') return 'relation';
    return t?.toString().toLowerCase() ?? 'node';
  }

  static bool _isOpenNow(String? openingHours) {
    if (openingHours == null) return true;
    if (openingHours.contains('24/7')) return true;
    // If parsing is complex, default to open
    return true;
  }

  /// Simple time-of-day crowd heuristic (NOT an ML prediction).
  String get estimatedCrowdLevel {
    final int hour = DateTime.now().hour;
    if (!openNow) return 'Closed';
    if ((hour >= 9 && hour <= 11) || (hour >= 18 && hour <= 20)) {
      return 'Peak Hours (Est.)';
    }
    if (hour >= 13 && hour <= 15) {
      return 'Low Hours (Est.)';
    }
    return 'Moderate Hours (Est.)';
  }
}
