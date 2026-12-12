class NearbyPlace {
  final String placeId; // composite OSM id e.g. "node/12345"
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
  final String? phoneNumber;
  final String? website;
  final String? openingHours;
  final bool hasVerifiedHours;
  final bool hasVerifiedRating;
  final String? description;
  final String? religion;
  final List<String> facilities;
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
    this.phoneNumber,
    this.website,
    this.openingHours,
    this.hasVerifiedHours = false,
    this.hasVerifiedRating = false,
    this.description,
    this.religion,
    this.facilities = const [],
    this.distanceInKm = 0.0,
  });

  /// Parse an Overpass API element (node/way/relation with center).
  factory NearbyPlace.fromOverpassJson(
    Map<String, dynamic> json,
    String categoryType,
  ) {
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

    final name =
        tags['name'] ?? tags['name:en'] ?? tags['operator'] ?? 'Unknown';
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

    // OSM does not provide crowd ratings; parse stars only when tagged.
    final parsedStars = double.tryParse(tags['stars']?.toString() ?? '');
    final double rating = parsedStars ?? 0.0;
    const int ratingsTotal = 0;

    final rawHours = _cleanTag(tags['opening_hours']);
    final bool hasVerifiedHours = rawHours != null;
    final bool openNow = _isOpenNow(rawHours);

    final phone =
        _cleanTag(tags['phone']) ??
        _cleanTag(tags['contact:phone']) ??
        _cleanTag(tags['contact:mobile']);
    final website =
        _cleanTag(tags['website']) ??
        _cleanTag(tags['contact:website']) ??
        _cleanTag(tags['url']);
    final description =
        _cleanTag(tags['description']) ?? _cleanTag(tags['note']);
    final religion =
        _cleanTag(tags['religion']) ?? _cleanTag(tags['denomination']);
    final facilities = _extractFacilitiesFromTags(tags);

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
      phoneNumber: phone,
      website: website,
      openingHours: rawHours,
      hasVerifiedHours: hasVerifiedHours,
      hasVerifiedRating: parsedStars != null && parsedStars > 0,
      description: description,
      religion: religion,
      facilities: facilities,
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
    Map<String, dynamic> json,
    String categoryType,
  ) {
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
    Map<String, dynamic> feature,
    String categoryType,
  ) {
    final geometry = feature['geometry'] as Map<String, dynamic>? ?? const {};
    final coords = geometry['coordinates'] as List<dynamic>? ?? const [];
    final lon = coords.isNotEmpty
        ? (coords[0] as num?)?.toDouble() ?? 0.0
        : 0.0;
    final lat = coords.length > 1
        ? (coords[1] as num?)?.toDouble() ?? 0.0
        : 0.0;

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
    'phoneNumber': phoneNumber,
    'website': website,
    'openingHours': openingHours,
    'hasVerifiedHours': hasVerifiedHours,
    'hasVerifiedRating': hasVerifiedRating,
    'description': description,
    'religion': religion,
    'facilities': facilities,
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
    phoneNumber: json['phoneNumber']?.toString(),
    website: json['website']?.toString(),
    openingHours: json['openingHours']?.toString(),
    hasVerifiedHours: json['hasVerifiedHours'] as bool? ?? false,
    hasVerifiedRating: json['hasVerifiedRating'] as bool? ?? false,
    description: json['description']?.toString(),
    religion: json['religion']?.toString(),
    facilities: (json['facilities'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(),
    distanceInKm: (json['distanceInKm'] as num?)?.toDouble() ?? 0.0,
  );

  // ─── Helpers ───────────────────────────────────────────────────────────────

  static String? _cleanTag(dynamic raw) {
    final s = raw?.toString().trim();
    if (s == null || s.isEmpty) return null;
    return s;
  }

  static List<String> _extractFacilitiesFromTags(Map<String, dynamic> tags) {
    final result = <String>[];
    final parking = _cleanTag(tags['parking'])?.toLowerCase();
    if (parking != null && parking != 'no') result.add('Parking');
    final wheelchair = _cleanTag(tags['wheelchair'])?.toLowerCase();
    if (wheelchair == 'yes' || wheelchair == 'limited') {
      result.add('Wheelchair Access');
    }
    if (_cleanTag(tags['toilets'])?.toLowerCase() == 'yes') {
      result.add('Restrooms');
    }
    if (_cleanTag(tags['drinking_water'])?.toLowerCase() == 'yes') {
      result.add('Drinking Water');
    }
    final wifi = _cleanTag(tags['internet_access'])?.toLowerCase();
    if (wifi != null && wifi != 'no') result.add('WiFi / Internet');
    if (_cleanTag(tags['emergency'])?.toLowerCase() == 'yes') {
      result.add('Emergency Care');
    }
    if (_cleanTag(tags['air_conditioning'])?.toLowerCase() == 'yes') {
      result.add('AC Available');
    }
    return result;
  }

  static String _nominatimType(dynamic t) {
    if (t == 'N') return 'node';
    if (t == 'W') return 'way';
    if (t == 'R') return 'relation';
    return t?.toString().toLowerCase() ?? 'node';
  }

  static bool _isOpenNow(String? openingHours) {
    if (openingHours == null || openingHours.trim().isEmpty) return true;
    final normalized = openingHours.trim().toLowerCase();
    if (normalized.contains('24/7')) return true;
    if (normalized == 'closed' || normalized == 'off') return false;

    // Best-effort parsing for common "HH:MM-HH:MM" daily ranges in local time.
    final match = RegExp(
      r'(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})',
    ).firstMatch(normalized);
    if (match != null) {
      final startH = int.tryParse(match.group(1)!) ?? 0;
      final startM = int.tryParse(match.group(2)!) ?? 0;
      final endH = int.tryParse(match.group(3)!) ?? 0;
      final endM = int.tryParse(match.group(4)!) ?? 0;
      final now = DateTime.now();
      final nowMinutes = now.hour * 60 + now.minute;
      final startMinutes = startH * 60 + startM;
      final endMinutes = endH * 60 + endM;
      if (endMinutes > startMinutes) {
        return nowMinutes >= startMinutes && nowMinutes <= endMinutes;
      } else if (endMinutes < startMinutes) {
        // Overnight schedule e.g. 18:00-02:00
        return nowMinutes >= startMinutes || nowMinutes <= endMinutes;
      }
    }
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
