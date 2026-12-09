import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import '../models/nearby_place.dart';
import '../models/place_details.dart';
import '../models/distance_info.dart';
import '../config/api_config.dart';

class OsmPlacesService {
  Future<List<NearbyPlace>> getNearbyPlaces({
    required Position position,
    required String categoryType,
    double radiusInMeters = 5000,
  }) async {
    // Only Hospitals is supported by the new backend currently, fallback handling can be added later
    final url = Uri.parse('${ApiConfig.baseUrl}/hospitals/nearby?lat=${position.latitude}&lon=${position.longitude}&radius=${radiusInMeters.toInt()}');
    
    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        
        return data.map((json) {
          return NearbyPlace(
            placeId: json['id'].toString(), // Use DB ID
            osmId: json['osm_id']?.toString(),
            osmType: 'node',
            name: json['name'] ?? 'Unknown',
            address: json['address'] ?? 'Unknown Address',
            latitude: (json['latitude'] as num).toDouble(),
            longitude: (json['longitude'] as num).toDouble(),
            rating: (json['rating'] as num?)?.toDouble() ?? 4.5,
            userRatingsTotal: 100,
            openNow: json['is_open'] ?? true,
            category: 'Hospitals',
            imageUrl: json['image_url']?.toString(),
            avgWaitMinutes: (json['avg_wait_minutes'] as num?)?.toInt() ?? 15,
            distanceInKm: (json['distance_km'] as num?)?.toDouble() ?? 0.0,
          );
        }).toList();
      } else {
        throw Exception('Failed to load from backend API: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }

  Future<List<NearbyPlace>> searchPlacesByText({
    required String query,
    required Position currentPosition,
    String categoryType = 'Hospitals',
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/hospitals/search?q=$query&lat=${currentPosition.latitude}&lon=${currentPosition.longitude}');
    
    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        
        return data.map((json) {
          return NearbyPlace(
            placeId: json['id'].toString(),
            osmId: json['osm_id']?.toString(),
            osmType: 'node',
            name: json['name'] ?? 'Unknown',
            address: json['address'] ?? 'Unknown Address',
            latitude: (json['latitude'] as num).toDouble(),
            longitude: (json['longitude'] as num).toDouble(),
            rating: (json['rating'] as num?)?.toDouble() ?? 4.5,
            userRatingsTotal: 100,
            openNow: json['is_open'] ?? true,
            category: 'Hospitals',
            imageUrl: json['image_url']?.toString(),
            avgWaitMinutes: (json['avg_wait_minutes'] as num?)?.toInt() ?? 15,
            distanceInKm: (json['distance_km'] as num?)?.toDouble() ?? 0.0,
          );
        }).toList();
      } else {
        throw Exception('Failed to load from backend API: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }

  Future<PlaceDetails> getPlaceDetails(NearbyPlace place) async {
    return PlaceDetails.fromNearbyPlace(place);
  }

  static double haversineDistanceKm(
    double lat1, double lon1, double lat2, double lon2) {
    const R = 6371.0; 
    final dLat = (lat2 - lat1) * (math.pi / 180);
    final dLon = (lon2 - lon1) * (math.pi / 180);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * (math.pi / 180)) *
            math.cos(lat2 * (math.pi / 180)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c;
  }

  static DistanceInfo haversineDistanceInfo(
      double fromLat, double fromLon, double toLat, double toLon) {
    final distKm = haversineDistanceKm(fromLat, fromLon, toLat, toLon);
    final distM = (distKm * 1000).round();
    final drivingMinutes = (distKm / 30 * 60).round(); 
    final walkingMinutes = (distKm / 5 * 60).round();  
    return DistanceInfo(
      distanceText: distKm < 1
          ? '$distM m'
          : '${distKm.toStringAsFixed(1)} km',
      distanceValue: distM,
      durationText: drivingMinutes < 1
          ? '< 1 min'
          : '$drivingMinutes min',
      durationValue: drivingMinutes * 60,
      walkingDurationText: walkingMinutes < 60
          ? '$walkingMinutes min walk'
          : '${(walkingMinutes / 60).toStringAsFixed(1)} hr walk',
    );
  }
}
