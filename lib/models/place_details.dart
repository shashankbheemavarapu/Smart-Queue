import 'nearby_place.dart';

class PlaceDetails {
  final String placeId;
  final String? osmId;
  final String? osmType;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final double rating;
  final int userRatingsTotal;
  final String? phoneNumber;
  final String? website;
  final bool openNow;
  final List<String> placeTypes;

  PlaceDetails({
    required this.placeId,
    this.osmId,
    this.osmType,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.rating,
    required this.userRatingsTotal,
    this.phoneNumber,
    this.website,
    required this.openNow,
    required this.placeTypes,
  });

  /// Build PlaceDetails directly from a NearbyPlace (no extra API call needed).
  factory PlaceDetails.fromNearbyPlace(NearbyPlace place, {
    String? phoneNumber,
    String? website,
  }) {
    return PlaceDetails(
      placeId: place.placeId,
      osmId: place.osmId,
      osmType: place.osmType,
      name: place.name,
      address: place.address,
      latitude: place.latitude,
      longitude: place.longitude,
      rating: place.rating,
      userRatingsTotal: place.userRatingsTotal,
      phoneNumber: phoneNumber,
      website: website,
      openNow: place.openNow,
      placeTypes: [place.category],
    );
  }

  /// Determine main category based on placeTypes list.
  String get category {
    if (placeTypes.any((t) => t.toLowerCase().contains('hospital'))) return 'Hospital';
    if (placeTypes.any((t) => t.toLowerCase().contains('temple') || t.toLowerCase().contains('worship'))) return 'Temple';
    if (placeTypes.any((t) => t.toLowerCase().contains('government'))) return 'Government Office';
    if (placeTypes.any((t) => t.toLowerCase().contains('restaurant'))) return 'Restaurant';
    if (placeTypes.any((t) => t.toLowerCase().contains('bus'))) return 'Transport Center';
    return placeTypes.isNotEmpty ? placeTypes.first : 'Public Service';
  }
}
