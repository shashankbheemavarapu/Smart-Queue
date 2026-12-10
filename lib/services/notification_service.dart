import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// Top-level background FCM handler required by `firebase_messaging`.
@pragma('vm:entry-point')
Future<void> smartQueueBackgroundMessageHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
  debugPrint(
    '[FCM Background] ${message.notification?.title ?? message.messageId}',
  );
}

class NotificationPayload {
  final String title;
  final String body;
  final String kind;
  final DateTime receivedAt;

  const NotificationPayload({
    required this.title,
    required this.body,
    required this.kind,
    required this.receivedAt,
  });
}

/// Manages Firebase Cloud Messaging permissions, token registration in Firestore,
/// foreground notifications, and turn-approaching / booking / renewal alerts.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final StreamController<NotificationPayload> _foregroundController =
      StreamController<NotificationPayload>.broadcast();
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedSub;
  bool _initialized = false;
  String? _lastRegisteredToken;

  Stream<NotificationPayload> get messages => _foregroundController.stream;

  String? get lastRegisteredToken => _lastRegisteredToken;

  /// Requests permission, fetches the FCM token (when configured), stores it in
  /// `users/{uid}.fcmTokens`, and listens to foreground/opened FCM messages.
  Future<NotificationSettings?> initialize({
    FirebaseMessaging? messagingOverride,
  }) async {
    if (_initialized) return null;
    if (Firebase.apps.isEmpty && messagingOverride == null) return null;

    try {
      final messaging = messagingOverride ?? FirebaseMessaging.instance;
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(
          smartQueueBackgroundMessageHandler,
        );
      }

      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      _onMessageSub = FirebaseMessaging.onMessage.listen((msg) {
        final title = msg.notification?.title ??
            msg.data['title']?.toString() ??
            'SmartQueue Update';
        final body = msg.notification?.body ??
            msg.data['body']?.toString() ??
            'Your queue status has changed.';
        _foregroundController.add(
          NotificationPayload(
            title: title,
            body: body,
            kind: msg.data['kind']?.toString() ?? 'fcm',
            receivedAt: DateTime.now(),
          ),
        );
      });

      _onOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
        debugPrint('[FCM Opened] ${msg.data}');
      });

      await registerDeviceToken(messagingOverride: messaging);
      _initialized = true;
      return settings;
    } catch (e) {
      debugPrint('[NotificationService] FCM initialization skipped/failed: $e');
      return null;
    }
  }

  /// Registers the current FCM device token onto `users/{uid}` in Firestore.
  Future<String?> registerDeviceToken({
    FirebaseMessaging? messagingOverride,
  }) async {
    if (Firebase.apps.isEmpty && messagingOverride == null) return null;
    try {
      final messaging = messagingOverride ?? FirebaseMessaging.instance;
      const vapidKey = String.fromEnvironment('FIREBASE_VAPID_KEY');
      final token = kIsWeb && vapidKey.isNotEmpty
          ? await messaging.getToken(vapidKey: vapidKey)
          : await messaging.getToken();
      _lastRegisteredToken = token;

      final user = FirebaseAuth.instance.currentUser;
      if (token != null && token.isNotEmpty && user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set(
          {
            'fcmTokens': FieldValue.arrayUnion([token]),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
      return token;
    } catch (e) {
      debugPrint('[NotificationService] Token registration skipped: $e');
      return null;
    }
  }

  void emitInAppAlert({
    required String title,
    required String body,
    String kind = 'local',
  }) {
    _foregroundController.add(
      NotificationPayload(
        title: title,
        body: body,
        kind: kind,
        receivedAt: DateTime.now(),
      ),
    );
  }

  Future<void> dispose() async {
    await _onMessageSub?.cancel();
    await _onOpenedSub?.cancel();
    _initialized = false;
  }
}
