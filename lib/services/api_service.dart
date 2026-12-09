import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../config/api_config.dart';
import '../models/nearby_place.dart';
import '../repositories/appointment_repository.dart';
import '../repositories/booking_repository.dart';
import '../repositories/queue_repository.dart';
import 'auth_service.dart';

class ApiService {
  static final AuthService _authService = AuthService();
  static final QueueRepository _queueRepo = QueueRepository();
  static final AppointmentRepository _appointmentRepo = AppointmentRepository();
  static final BookingRepository _bookingRepo = BookingRepository();

  // ── Profile (Firestore `users/{uid}`) ──────────────────────────────────────
  static Future<Map<String, dynamic>?> getUserProfile() async {
    try {
      return await _authService.fetchUserProfile();
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> updateUserProfile(
    Map<String, dynamic> data,
  ) async {
    try {
      return await _authService.updateUserProfile(data);
    } catch (_) {
      return null;
    }
  }

  // ── User Queue History & Saved Places ──────────────────────────────────────
  static Future<List<Map<String, dynamic>>> getUserQueueHistory() async {
    try {
      final tokens = await _queueRepo.watchMyTokens().first;
      return tokens
          .map((t) => {
                'id': t.tokenId,
                'title': t.placeName,
                'category': t.category,
                'status': t.status.toUpperCase(),
                'token_number': t.tokenNumber,
                'wait_time': '${t.estimatedWaitMinutes}m',
                'date_str': DateFormat('MMM d, h:mm a').format(t.createdAt),
              })
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> getSavedServices() async {
    final uid = _authService.currentUserId;
    if (uid == null || Firebase.apps.isEmpty) return [];
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('saved_places')
          .orderBy('savedAt', descending: true)
          .get();
      return snap.docs.map((d) => d.data()).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> toggleSavedPlace(
    NearbyPlace place, {
    required bool save,
  }) async {
    final uid = _authService.currentUserId;
    if (uid == null || Firebase.apps.isEmpty) {
      throw Exception('Please sign in to bookmark places.');
    }
    final safeId = QueueRepository.docIdFor(place.placeId);
    final ref = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('saved_places')
        .doc(safeId);
    if (save) {
      await ref.set({
        'placeId': place.placeId,
        'title': place.name,
        'subtitle': place.address,
        'category': place.category,
        'image_url': place.imageUrl,
        'savedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await ref.delete();
    }
  }

  // ── Queues & Emergency Token Booking ───────────────────────────────────────
  static Future<Map<String, dynamic>?> bookHospitalToken(
    String placeId, {
    String? placeName,
    bool isEmergency = false,
  }) async {
    final token = await _queueRepo.joinQueue(
      placeId,
      placeName: placeName,
      category: 'Hospital',
      queueType: isEmergency ? 'Emergency Priority' : 'General Consultation',
      isEmergency: isEmergency,
    );
    return {
      'token_id': token.tokenId,
      'token_number': token.tokenNumber,
      'position': token.positionNumber,
      'estimated_wait': token.estimatedWaitMinutes,
    };
  }

  // ── Doctors & Recommendations from Firestore ───────────────────────────────
  static Future<List<Map<String, dynamic>>> getDoctors(String placeId) async {
    if (Firebase.apps.isNotEmpty) {
      try {
        final safeId = QueueRepository.docIdFor(placeId);
        final snap = await FirebaseFirestore.instance
            .collection('queues')
            .doc(safeId)
            .collection('doctors')
            .get();
        if (snap.docs.isNotEmpty) {
          return snap.docs.map((d) => d.data()).toList();
        }
      } catch (_) {}
    }
    return const [
      {
        'name': 'Dr. Priya Sharma',
        'specialization': 'General Medicine',
        'rating': 4.8,
        'years': 12,
        'available': true,
        'nextTime': 'Now',
        'isDemoFallback': true,
      },
      {
        'name': 'Dr. Arjun Mehta',
        'specialization': 'Cardiology',
        'rating': 4.7,
        'years': 9,
        'available': true,
        'nextTime': '2:30 PM',
        'isDemoFallback': true,
      },
      {
        'name': 'Dr. Kavitha R.',
        'specialization': 'Orthopedics',
        'rating': 4.9,
        'years': 14,
        'available': false,
        'nextTime': '4:00 PM',
        'isDemoFallback': true,
      },
    ];
  }

  static Future<Map<String, dynamic>?> getRecommendation() async {
    try {
      final queues = await _queueRepo.watchAllQueues(limit: 10).first;
      if (queues.isEmpty) return null;
      queues.sort(
        (a, b) => a.estimatedWaitingMinutes.compareTo(b.estimatedWaitingMinutes),
      );
      final best = queues.first;
      return {
        'place_id': best.rawPlaceId,
        'name': best.placeName,
        'category': best.category,
        'reason':
            'Lowest live wait right now (~${best.estimatedWaitingMinutes} mins, serving ${best.nowServingToken})',
        'estimated_wait': best.estimatedWaitingMinutes,
      };
    } catch (_) {
      return null;
    }
  }

  // ── Personal Analytics computed from user's Firestore docs ─────────────────
  static Future<Map<String, dynamic>> getDashboardStats() async {
    try {
      final tokens = await _queueRepo.watchMyTokens().first;
      final appointments = await _appointmentRepo.watchMyAppointments().first;
      final bookings = await _bookingRepo.watchMyBookings().first;

      final totalJoined = tokens.length + appointments.length + bookings.length;
      final totalMinutesSaved = tokens.fold<int>(
            0,
            (acc, t) => acc + t.estimatedWaitMinutes,
          ) +
          (appointments.length * 20) +
          (bookings.length * 15);

      final countsByCat = <String, int>{};
      for (final t in tokens) {
        countsByCat[t.category] = (countsByCat[t.category] ?? 0) + 1;
      }
      for (final a in appointments) {
        countsByCat[a.category] = (countsByCat[a.category] ?? 0) + 1;
      }
      for (final b in bookings) {
        final label = b.bookingType == 'temple_darshan' ? 'Temple' : 'Restaurant';
        countsByCat[label] = (countsByCat[label] ?? 0) + 1;
      }

      String mostVisited = 'None yet';
      int topCount = 0;
      countsByCat.forEach((cat, catCount) {
        if (catCount > topCount) {
          topCount = catCount;
          mostVisited = cat;
        }
      });

      final avgMinutes = totalJoined == 0
          ? 0
          : (totalMinutesSaved / totalJoined).round();

      return {
        'queues_joined': totalJoined,
        'time_saved': totalMinutesSaved >= 60
            ? '${(totalMinutesSaved / 60).toStringAsFixed(1)}h'
            : '${totalMinutesSaved}m',
        'time_saved_minutes': totalMinutesSaved,
        'most_visited': mostVisited,
        'avg_duration': '${avgMinutes}m',
        'ai_score': (totalJoined * 12).clamp(0, 100),
      };
    } catch (_) {
      return {
        'queues_joined': 0,
        'time_saved': '0m',
        'time_saved_minutes': 0,
        'most_visited': 'None yet',
        'avg_duration': '0m',
        'ai_score': 0,
      };
    }
  }

  // ── AI QueueBot: Cloud Function + transparent rule-based fallback ───────────
  static Future<Map<String, dynamic>> askAIChat(
    String message, {
    double? latitude,
    double? longitude,
  }) async {
    final functionUrl = ApiConfig.queueBotFunctionUrl;
    if (functionUrl.isNotEmpty) {
      try {
        final response = await http
            .post(
              Uri.parse(functionUrl),
              headers: const {'Content-Type': 'application/json'},
              body: json.encode({
                'message': message,
                'latitude': latitude,
                'longitude': longitude,
              }),
            )
            .timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) {
          final data = json.decode(response.body) as Map<String, dynamic>;
          if (data['reply'] != null) {
            return {
              'reply': data['reply'].toString(),
              'source': 'cloud_function',
            };
          }
        }
      } catch (_) {
        // Fall through cleanly to the transparent rule-based assistant.
      }
    }

    return _ruleBasedQueueBotReply(message);
  }

  static Future<Map<String, dynamic>> _ruleBasedQueueBotReply(
    String message,
  ) async {
    final q = message.toLowerCase();
    final queues = await _queueRepo.watchAllQueues(limit: 12).first;

    if (q.contains('book') || q.contains('how') || q.contains('slot')) {
      return {
        'reply':
            'To book a queue or appointment:\n'
            '1. Open the Services tab and pick Hospitals, Temples, Restaurants, or Govt Offices.\n'
            '2. Select any nearby place to view live wait time.\n'
            '3. Tap "Join Queue" for an instant live token or "Book Appointment" for a scheduled time slot.\n\n'
            '(Rule-based offline assistant — Cloud Functions not configured)',
        'source': 'rule_based_fallback',
      };
    }

    if (q.contains('emergency') || q.contains('priority') || q.contains('urgent')) {
      return {
        'reply':
            'For urgent hospital care, open the Hospital Details screen and tap the red "Emergency Priority Token" card. It creates an `EMERGENCY-E` priority token in Firestore immediately.\n\n'
            '(Rule-based assistant based on live queue service)',
        'source': 'rule_based_fallback',
      };
    }

    String categoryHint = '';
    if (q.contains('hospital') || q.contains('clinic') || q.contains('doctor')) {
      categoryHint = 'hospital';
    } else if (q.contains('temple') || q.contains('darshan')) {
      categoryHint = 'temple';
    } else if (q.contains('dining') || q.contains('restaurant') || q.contains('food')) {
      categoryHint = 'restaurant';
    } else if (q.contains('govt') || q.contains('rto') || q.contains('office')) {
      categoryHint = 'govt';
    }

    final matching = categoryHint.isEmpty
        ? queues
        : queues
            .where((item) => item.category.toLowerCase().contains(categoryHint))
            .toList();

    final list = matching.isNotEmpty ? matching : queues;
    if (list.isNotEmpty) {
      list.sort(
        (a, b) => a.estimatedWaitingMinutes.compareTo(b.estimatedWaitingMinutes),
      );
      final top = list.take(3).map((item) =>
          '• ${item.placeName} (${item.category}): ~${item.estimatedWaitingMinutes}m wait, ${item.waitingCount} waiting (serving ${item.nowServingToken})');
      return {
        'reply':
            'Live queue snapshot from Firestore:\n${top.join('\n')}\n\n'
            '(Rule-based assistant from live queue data)',
        'source': 'rule_based_fallback',
      };
    }

    return {
      'reply':
          'No live queues are populated yet. Browse Nearby Services to discover hospitals, temples, restaurants, or government offices near you and generate the first token!\n\n'
          '(Rule-based assistant)',
      'source': 'rule_based_fallback',
    };
  }
}
