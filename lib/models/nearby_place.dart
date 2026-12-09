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

    // OSM rarely has ratings; use a plausible mock based on amenity type
    final double rating = _mockRating(tags);
    final int ratingsTotal = _mockRatingsTotal(tags);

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
      avgWaitMinutes: 15,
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
      rating: 4.0, // Nominatim has no ratings
      userRatingsTotal: 0,
      openNow: true,
      category: categoryType,
      imageUrl: null,
      avgWaitMinutes: 15,
    );
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  static String _nominatimType(dynamic t) {
    if (t == 'N') return 'node';
    if (t == 'W') return 'way';
    if (t == 'R') return 'relation';
    return t?.toString().toLowerCase() ?? 'node';
  }

  static double _mockRating(Map<String, dynamic> tags) {
    // Hospitals/clinics with emergency services get higher mock ratings
    if (tags['emergency'] == 'yes') return 4.3;
    if (tags['healthcare'] == 'hospital') return 4.1;
    return 3.8;
  }

  static int _mockRatingsTotal(Map<String, dynamic> tags) {
    if (tags['beds'] != null) {
      final beds = int.tryParse(tags['beds'].toString()) ?? 50;
      return beds * 10; // heuristic: bigger hospital → more reviews
    }
    return 120;
  }

  static bool _isOpenNow(String? openingHours) {
    if (openingHours == null) return true;
    if (openingHours.contains('24/7')) return true;
    // If parsing is complex, default to open
    return true;
  }

  /// AI Crowd Estimation Logic — time-of-day heuristic.
  String get estimatedCrowdLevel {
    final int hour = DateTime.now().hour;
    if (!openNow) return 'Closed';
    double timeModifier = 1.0;
    if (hour >= 8 && hour <= 11) {
      timeModifier = 1.2;
    } else if (hour >= 18 && hour <= 21) {
      timeModifier = 1.5;
    } else if (hour >= 13 && hour <= 15) {
      timeModifier = 0.8;
    }
    final double estimatedCount = userRatingsTotal * timeModifier;
    if (estimatedCount < 500) return 'Low';
    if (estimatedCount < 2000) return 'Medium';
    return 'High';
  }
}
