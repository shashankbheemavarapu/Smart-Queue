import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
  final String? placeId;
  final String? tokenId;
  final DateTime receivedAt;

  const NotificationPayload({
    required this.title,
    required this.body,
    required this.kind,
    this.placeId,
    this.tokenId,
    required this.receivedAt,
  });
}

class NotificationTapEvent {
  final String kind;
  final String? placeId;
  final String? tokenId;
  final Map<String, dynamic> data;

  const NotificationTapEvent({
    required this.kind,
    this.placeId,
    this.tokenId,
    this.data = const {},
  });
}

/// Manages Firebase Cloud Messaging permissions, Android notification channels,
/// token registration/refresh in Firestore, foreground/background/terminated
/// message handling, and notification tap navigation events.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const MethodChannel _androidChannel = MethodChannel(
    'com.example.smart_queue/notifications',
  );

  final StreamController<NotificationPayload> _foregroundController =
      StreamController<NotificationPayload>.broadcast();
  final StreamController<NotificationTapEvent> _tapController =
      StreamController<NotificationTapEvent>.broadcast();

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedSub;
  StreamSubscription<String>? _onTokenRefreshSub;
  StreamSubscription<User?>? _authSub;

  bool _initialized = false;
  bool _channelHandlerBound = false;
  String? _lastRegisteredToken;
  String? _lastRegisteredUid;
  AuthorizationStatus? _lastPermissionStatus;
  NotificationTapEvent? _pendingTap;
  final Set<String> _seenMessageKeys = <String>{};

  Stream<NotificationPayload> get messages => _foregroundController.stream;
  Stream<NotificationTapEvent> get onTap => _tapController.stream;

  String? get lastRegisteredToken => _lastRegisteredToken;
  AuthorizationStatus? get lastPermissionStatus => _lastPermissionStatus;

  NotificationTapEvent? takePendingTap() {
    final tap = _pendingTap;
    _pendingTap = null;
    return tap;
  }

  /// Ensures Android channel exists, requests runtime notification permission,
  /// binds foreground/background/terminated handlers, and syncs FCM token to Firestore.
  Future<NotificationSettings?> initialize({
    FirebaseMessaging? messagingOverride,
  }) async {
    if (_initialized) return null;
    if (Firebase.apps.isEmpty && messagingOverride == null) return null;

    try {
      await _ensureAndroidChannelAndTapBridge();

      final messaging = messagingOverride ?? FirebaseMessaging.instance;
      if (!kIsWeb && messagingOverride == null) {
        FirebaseMessaging.onBackgroundMessage(
          smartQueueBackgroundMessageHandler,
        );
      }

      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      _lastPermissionStatus = settings.authorizationStatus;

      try {
        await messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      } catch (_) {}

      _onMessageSub = FirebaseMessaging.onMessage.listen((msg) {
        final title =
            msg.notification?.title ??
            msg.data['title']?.toString() ??
            'SmartQueue Update';
        final body =
            msg.notification?.body ??
            msg.data['body']?.toString() ??
            'Your queue status has changed.';
        final kind = msg.data['kind']?.toString() ?? 'fcm';
        final placeId = msg.data['placeId']?.toString();
        final tokenId = msg.data['tokenId']?.toString();

        final dedupKey = msg.messageId ?? '$kind|$title|$body|${tokenId ?? ''}';
        if (_isDuplicateMessage(dedupKey)) return;

        final payload = NotificationPayload(
          title: title,
          body: body,
          kind: kind,
          placeId: placeId,
          tokenId: tokenId,
          receivedAt: DateTime.now(),
        );
        _foregroundController.add(payload);

        // Display a real Android heads-up notification even while the app is foregrounded.
        _showAndroidLocalNotification(
          title: title,
          body: body,
          kind: kind,
          placeId: placeId,
          tokenId: tokenId,
        );
      });

      _onOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
        _dispatchTapFromRemoteMessage(msg);
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        _dispatchTapFromRemoteMessage(initialMsg, queueIfUnconsumed: true);
      }

      if (messagingOverride == null) {
        _onTokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
          _persistTokenForCurrentUser(newToken);
        });
        _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
          if (user != null) {
            registerDeviceToken(messagingOverride: messaging);
          } else {
            _lastRegisteredUid = null;
          }
        });
      }

      await registerDeviceToken(messagingOverride: messaging);
      _initialized = true;
      return settings;
    } catch (e) {
      debugPrint('[NotificationService] FCM initialization skipped/failed: $e');
      return null;
    }
  }

  Future<void> _ensureAndroidChannelAndTapBridge() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (!_channelHandlerBound) {
      _channelHandlerBound = true;
      _androidChannel.setMethodCallHandler((call) async {
        if (call.method == 'onLocalNotificationTap' && call.arguments is Map) {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          _emitTapEvent(
            NotificationTapEvent(
              kind: args['kind']?.toString() ?? 'fcm',
              placeId: _nonEmptyOrNull(args['placeId']),
              tokenId: _nonEmptyOrNull(args['tokenId']),
              data: args,
            ),
          );
        }
      });
    }
    try {
      await _androidChannel.invokeMethod('ensureChannel');
      final initialLocalTap = await _androidChannel.invokeMethod(
        'consumeInitialTap',
      );
      if (initialLocalTap is Map) {
        final args = Map<String, dynamic>.from(initialLocalTap);
        _emitTapEvent(
          NotificationTapEvent(
            kind: args['kind']?.toString() ?? 'fcm',
            placeId: _nonEmptyOrNull(args['placeId']),
            tokenId: _nonEmptyOrNull(args['tokenId']),
            data: args,
          ),
          queueIfUnconsumed: true,
        );
      }
    } catch (_) {}
  }

  Future<void> _showAndroidLocalNotification({
    required String title,
    required String body,
    required String kind,
    String? placeId,
    String? tokenId,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _androidChannel.invokeMethod('showLocalNotification', {
        'title': title,
        'body': body,
        'kind': kind,
        'placeId': placeId ?? '',
        'tokenId': tokenId ?? '',
      });
    } catch (_) {}
  }

  bool _isDuplicateMessage(String key) {
    if (_seenMessageKeys.contains(key)) return true;
    if (_seenMessageKeys.length > 100) {
      _seenMessageKeys.clear();
    }
    _seenMessageKeys.add(key);
    return false;
  }

  void _dispatchTapFromRemoteMessage(
    RemoteMessage msg, {
    bool queueIfUnconsumed = false,
  }) {
    final data = Map<String, dynamic>.from(msg.data);
    final tap = NotificationTapEvent(
      kind: data['kind']?.toString() ?? 'queue_update',
      placeId: _nonEmptyOrNull(data['placeId']),
      tokenId: _nonEmptyOrNull(data['tokenId']),
      data: data,
    );
    _emitTapEvent(tap, queueIfUnconsumed: queueIfUnconsumed);
  }

  void _emitTapEvent(
    NotificationTapEvent tap, {
    bool queueIfUnconsumed = false,
  }) {
    if (queueIfUnconsumed && !_tapController.hasListener) {
      _pendingTap = tap;
      return;
    }
    _pendingTap = tap;
    _tapController.add(tap);
  }

  String? _nonEmptyOrNull(dynamic val) {
    final s = val?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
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
      if (token != null && token.isNotEmpty) {
        await _persistTokenForCurrentUser(token);
      }
      return token;
    } catch (e) {
      debugPrint('[NotificationService] Token registration skipped: $e');
      return null;
    }
  }

  Future<void> _persistTokenForCurrentUser(String token) async {
    if (token.isEmpty) return;
    if (Firebase.apps.isEmpty) {
      _lastRegisteredToken = token;
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _lastRegisteredToken = token;
      return;
    }
    if (_lastRegisteredUid == user.uid && _lastRegisteredToken == token) {
      return;
    }
    _lastRegisteredToken = token;
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'fcmTokens': FieldValue.arrayUnion([token]),
        'isAnonymous': user.isAnonymous,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      _lastRegisteredUid = user.uid;
    } catch (e) {
      debugPrint('[NotificationService] Firestore token save skipped: $e');
    }
  }

  void emitInAppAlert({
    required String title,
    required String body,
    String kind = 'local',
    String? placeId,
    String? tokenId,
    bool showSystemNotification = false,
  }) {
    final dedupKey = 'local|$kind|$title|$body|${tokenId ?? ''}';
    if (_isDuplicateMessage(dedupKey)) return;
    _foregroundController.add(
      NotificationPayload(
        title: title,
        body: body,
        kind: kind,
        placeId: placeId,
        tokenId: tokenId,
        receivedAt: DateTime.now(),
      ),
    );
    if (showSystemNotification) {
      _showAndroidLocalNotification(
        title: title,
        body: body,
        kind: kind,
        placeId: placeId,
        tokenId: tokenId,
      );
    }
  }

  Future<void> dispose() async {
    await _onMessageSub?.cancel();
    await _onOpenedSub?.cancel();
    await _onTokenRefreshSub?.cancel();
    await _authSub?.cancel();
    _initialized = false;
  }
}
