import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/search_result_model.dart';

class ApiService {
  // ── Auth ────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>?> login(String email, String password) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': email, 'password': password}),
      );
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'full_name': fullName, 'email': email, 'password': password}),
      );
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  // ── Services ─────────────────────────────────────────────────────────
  static Future<List<dynamic>> getServices(String city) async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/services?city=$city'));
      if (response.statusCode == 200) return json.decode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  // ── Queues ────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>?> joinQueue(int serviceId) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/queues/join?service_id=$serviceId&user_id=1'),
      );
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  // ── Dashboard & Analytics ─────────────────────────────────────────────
  static Future<Map<String, dynamic>?> getDashboardStats(String userName) async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/dashboard/stats?user_name=$userName'));
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> getRecommendation(double lat, double lon) async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/recommendation?lat=$lat&lon=$lon'));
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<List<dynamic>> getDoctors(int hospitalId) async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/hospitals/$hospitalId/doctors'));
      if (response.statusCode == 200) return json.decode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  // ── Global Search ───────────────────────────────────────────────────────────
  static Future<List<SearchResultModel>> globalSearch(String query) async {
    if (query.trim().length < 2) return [];
    try {
      final encodedQ = Uri.encodeQueryComponent(query.trim());
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/search?q=$encodedQ'),
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((e) => SearchResultModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // ── Restaurants & Smart Dining ──────────────────────────────────────────────
  static Future<List<dynamic>> fetchRestaurants() async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/restaurants'));
      if (response.statusCode == 200) return json.decode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> fetchRestaurantDetails(int id) async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/restaurants/$id'));
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> joinDiningQueue(
    int restaurantId, {
    String userName = 'Guest',
    int partySize = 2,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/restaurants/$restaurantId/join_queue'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_name': userName, 'party_size': partySize}),
      );
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  // ── Emergency Token Booking ─────────────────────────────────────────────
  static Future<Map<String, dynamic>?> bookHospitalToken(
    int hospitalId, {
    bool isEmergency = false,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/queue/$hospitalId/book'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'is_emergency': isEmergency}),
      );
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  // ── AI QueueBot & Geo-Fence Proximity ─────────────────────────────────────
  static Future<Map<String, dynamic>?> askAIChat(
    String message, {
    double? latitude,
    double? longitude,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/ai/chat'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'message': message,
          'latitude': latitude,
          'longitude': longitude,
        }),
      );
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> checkGeofence(
    double lat,
    double lon,
    int placeId, {
    String placeType = 'hospital',
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/geofence/check'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'latitude': lat,
          'longitude': lon,
          'target_place_id': placeId,
          'place_type': placeType,
        }),
      );
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> checkGeofenceProximity(double lat, double lon, int placeId) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/geofence/check'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'latitude': lat,
          'longitude': lon,
          'target_place_id': placeId,
        }),
      );
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  // ── User Profile & Wallet ─────────────────────────────────────────────
  static Future<Map<String, dynamic>?> getUserProfile() async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/user/profile'));
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> updateUserProfile(Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/user/profile'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode == 200) return json.decode(response.body);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<List<dynamic>> getUserQueueHistory() async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/user/queue_history'));
      if (response.statusCode == 200) return json.decode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> getSavedServices() async {
    try {
      final response = await http.get(Uri.parse('${ApiConfig.baseUrl}/user/saved_services'));
      if (response.statusCode == 200) return json.decode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }
}
