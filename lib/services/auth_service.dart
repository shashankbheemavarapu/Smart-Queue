import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User-facing exception thrown by [AuthService].
class AuthException implements Exception {
  final String message;
  final String? code;

  const AuthException(this.message, {this.code});

  @override
  String toString() => message;
}

class AuthService {
  static const String _localOnboardingKey = 'onboarding_completed';
  static const String _defaultGoogleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '989885937200-tvq8ojifvkb48g3as5mrb7o54rnm3ihq.apps.googleusercontent.com',
  );

  final FirebaseAuth? _injectedAuth;
  final FirebaseFirestore? _injectedFirestore;
  bool _googleInitialized = false;

  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _injectedAuth = auth,
      _injectedFirestore = firestore;

  bool get _isFirebaseReady => Firebase.apps.isNotEmpty;

  FirebaseAuth get _auth => _injectedAuth ?? FirebaseAuth.instance;
  FirebaseFirestore get _firestore =>
      _injectedFirestore ?? FirebaseFirestore.instance;

  User? get currentUser {
    if (!_isFirebaseReady && _injectedAuth == null) return null;
    return _auth.currentUser;
  }

  String? get currentUserId => currentUser?.uid;

  String get currentUserDisplayName {
    final user = currentUser;
    if (user == null) return 'there';
    if (user.isAnonymous) return 'Guest';
    final displayName = user.displayName?.trim();
    if (displayName != null && displayName.isNotEmpty) {
      return displayName;
    }
    final email = user.email?.trim();
    if (email != null && email.contains('@')) {
      return email.split('@').first;
    }
    return 'there';
  }

  Stream<User?> authStateChanges() {
    if (!_isFirebaseReady && _injectedAuth == null) {
      return Stream.value(null);
    }
    return _auth.authStateChanges();
  }

  /// Checks whether the current user holds trusted staff privileges via
  /// Admin-assigned Custom Claims or server-only `staff_users/{uid}` doc.
  Future<bool> isStaffUser() async {
    final user = currentUser;
    if (user == null || user.isAnonymous) return false;
    try {
      final tokenResult = await user.getIdTokenResult();
      if (tokenResult.claims?['staff'] == true) return true;
      if (!_isFirebaseReady && _injectedFirestore == null) return false;
      final staffSnap = await _firestore
          .collection('staff_users')
          .doc(user.uid)
          .get();
      return staffSnap.exists && staffSnap.data()?['active'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Streams whether the current signed-in user is an authorized staff member.
  Stream<bool> watchIsStaff() {
    final user = currentUser;
    if (user == null ||
        user.isAnonymous ||
        (!_isFirebaseReady && _injectedFirestore == null)) {
      return Stream.value(false);
    }
    return _firestore
        .collection('staff_users')
        .doc(user.uid)
        .snapshots()
        .asyncMap((snap) async {
          if (snap.exists && snap.data()?['active'] == true) return true;
          try {
            final tokenResult = await user.getIdTokenResult();
            return tokenResult.claims?['staff'] == true;
          } catch (_) {
            return false;
          }
        })
        .handleError((_) => false);
  }

  Future<UserCredential> signUpWithEmail(
    String name,
    String email,
    String password,
  ) async {
    _requireFirebase();
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user != null) {
        final trimmedName = name.trim();
        await user.updateDisplayName(trimmedName);
        await user.reload();
        await _createOrUpdateUserDoc(
          _auth.currentUser ?? user,
          displayName: trimmedName,
          createIfMissingOnly: false,
        );
      }
      return credential;
    } on FirebaseAuthException catch (e) {
      throw AuthException(
        mapAuthError(e, provider: 'Email/Password'),
        code: e.code,
      );
    } on FirebaseException catch (e) {
      throw AuthException(
        e.message ?? 'Could not save user profile.',
        code: e.code,
      );
    } catch (e) {
      throw AuthException('Sign up failed: $e');
    }
  }

  Future<UserCredential> signInWithEmail(String email, String password) async {
    _requireFirebase();
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user != null) {
        await _createOrUpdateUserDoc(user, createIfMissingOnly: true);
      }
      return credential;
    } on FirebaseAuthException catch (e) {
      throw AuthException(
        mapAuthError(e, provider: 'Email/Password'),
        code: e.code,
      );
    } catch (e) {
      throw AuthException('Sign in failed: $e');
    }
  }

  Future<void> sendPasswordReset(String email) async {
    _requireFirebase();
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthException(mapAuthError(e), code: e.code);
    } catch (e) {
      throw AuthException('Could not send password reset email: $e');
    }
  }

  Future<UserCredential> signInAsGuest() async {
    _requireFirebase();
    try {
      final credential = await _auth.signInAnonymously();
      final user = credential.user;
      if (user != null) {
        await _createOrUpdateUserDoc(
          user,
          displayName: 'Guest User',
          createIfMissingOnly: true,
        );
      }
      return credential;
    } on FirebaseAuthException catch (e) {
      throw AuthException(
        mapAuthError(e, provider: 'Anonymous (Guest)'),
        code: e.code,
      );
    } catch (e) {
      throw AuthException('Guest sign-in failed: $e');
    }
  }

  Future<UserCredential> signInWithGoogle() async {
    _requireFirebase();
    try {
      late final UserCredential credential;
      if (kIsWeb) {
        final provider = GoogleAuthProvider()..addScope('email');
        credential = await _auth.signInWithPopup(provider);
      } else {
        if (!_googleInitialized) {
          final serverClientId = _defaultGoogleServerClientId.trim();
          await GoogleSignIn.instance.initialize(
            serverClientId: serverClientId.isEmpty ? null : serverClientId,
          );
          _googleInitialized = true;
        }
        final account = await GoogleSignIn.instance.authenticate();
        final idToken = account.authentication.idToken;
        final authz = await account.authorizationClient.authorizationForScopes(
          const ['email', 'profile'],
        );
        if (idToken == null || idToken.isEmpty) {
          throw const AuthException(
            'Google did not return an ID token. Verify serverClientId and Android SHA-1/SHA-256 configuration in Firebase Console.',
            code: 'clientConfigurationError',
          );
        }
        final oauthCredential = GoogleAuthProvider.credential(
          idToken: idToken,
          accessToken: authz?.accessToken,
        );
        credential = await _auth.signInWithCredential(oauthCredential);
      }

      final user = credential.user;
      if (user != null) {
        await _createOrUpdateUserDoc(user, createIfMissingOnly: true);
      }
      return credential;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        throw const AuthException(
          'Google sign-in was cancelled.',
          code: 'popup-closed-by-user',
        );
      }
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError) {
        throw AuthException(
          'Google Sign-In OAuth configuration error on Android (${e.description ?? 'verify Web serverClientId and release/debug SHA-1 & SHA-256 fingerprints in Firebase Console'}).',
          code: e.code.name,
        );
      }
      if (e.code == GoogleSignInExceptionCode.providerConfigurationError ||
          e.code == GoogleSignInExceptionCode.uiUnavailable) {
        throw AuthException(
          'Google Play Services is unavailable or needs updating (${e.description ?? e.code.name}).',
          code: e.code.name,
        );
      }
      final descLower = (e.description ?? '').toLowerCase();
      if (descLower.contains('network') ||
          descLower.contains('connection') ||
          descLower.contains('timeout')) {
        throw const AuthException(
          'Network error during Google sign-in. Please check your internet connection.',
          code: 'network-request-failed',
        );
      }
      throw AuthException(
        e.description ?? 'Google sign-in failed (${e.code.name}).',
        code: e.code.name,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(mapAuthError(e, provider: 'Google'), code: e.code);
    } on AuthException {
      rethrow;
    } catch (e) {
      throw AuthException('Google sign-in failed: $e');
    }
  }

  Future<void> signOut() async {
    if (!_isFirebaseReady && _injectedAuth == null) return;
    if (!kIsWeb && _googleInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    await _auth.signOut();
  }

  Future<void> markLocalOnboardingSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_localOnboardingKey, true);
  }

  Future<bool> hasSeenLocalOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_localOnboardingKey) ?? false;
  }

  Future<void> completeOnboardingForUser() async {
    await markLocalOnboardingSeen();
    final uid = currentUserId;
    if (uid == null || !_isFirebaseReady) return;
    await _firestore.collection('users').doc(uid).set({
      'onboardingCompleted': true,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Stream<Map<String, dynamic>?> watchUserProfile(String uid) {
    if (!_isFirebaseReady && _injectedFirestore == null) {
      return Stream.value(null);
    }
    return _firestore.collection('users').doc(uid).snapshots().map((snap) {
      if (!snap.exists) return null;
      return snap.data();
    });
  }

  Future<Map<String, dynamic>?> fetchUserProfile() async {
    final user = currentUser;
    if (user == null) return null;
    final snap = await _firestore.collection('users').doc(user.uid).get();
    if (!snap.exists) {
      await _createOrUpdateUserDoc(user, createIfMissingOnly: true);
      final refreshed = await _firestore
          .collection('users')
          .doc(user.uid)
          .get();
      return refreshed.data();
    }
    return snap.data();
  }

  Future<Map<String, dynamic>> updateUserProfile(
    Map<String, dynamic> updateData,
  ) async {
    _requireFirebase();
    final user = currentUser;
    if (user == null) {
      throw const AuthException('Please sign in to update your profile.');
    }

    final payload = Map<String, dynamic>.from(updateData);
    payload['updatedAt'] = FieldValue.serverTimestamp();

    final newName =
        payload['full_name']?.toString().trim() ??
        payload['fullName']?.toString().trim();
    if (newName != null && newName.isNotEmpty) {
      payload['fullName'] = newName;
      payload['full_name'] = newName;
      await user.updateDisplayName(newName);
    }

    await _firestore
        .collection('users')
        .doc(user.uid)
        .set(payload, SetOptions(merge: true));

    final updated = await _firestore.collection('users').doc(user.uid).get();
    return updated.data() ?? payload;
  }

  Future<void> _createOrUpdateUserDoc(
    User user, {
    String? displayName,
    required bool createIfMissingOnly,
  }) async {
    final docRef = _firestore.collection('users').doc(user.uid);
    if (createIfMissingOnly) {
      final existing = await docRef.get();
      if (existing.exists) return;
    }

    final seenLocal = await hasSeenLocalOnboarding();
    final resolvedName = (displayName != null && displayName.trim().isNotEmpty)
        ? displayName.trim()
        : (user.displayName?.trim().isNotEmpty == true
              ? user.displayName!.trim()
              : (user.isAnonymous
                    ? 'Guest User'
                    : (user.email?.split('@').first ?? 'SmartQueue User')));

    await docRef.set({
      'uid': user.uid,
      'fullName': resolvedName,
      'full_name': resolvedName,
      'email': user.email ?? '',
      'phone': user.phoneNumber ?? '',
      'photoUrl': user.photoURL,
      'isAnonymous': user.isAnonymous,
      'memberTier': user.isAnonymous ? 'Guest Access' : 'FastPass Member',
      'geofenceEnabled': true,
      'notificationsEnabled': true,
      'onboardingCompleted': seenLocal,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  void _requireFirebase() {
    if (!_isFirebaseReady && _injectedAuth == null) {
      throw const AuthException(
        'Firebase is not initialized. Please check your configuration and restart.',
      );
    }
  }

  static String mapAuthError(FirebaseAuthException e, {String? provider}) {
    switch (e.code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password. Please check and try again.';
      case 'user-not-found':
        return 'No account found with this email address.';
      case 'email-already-in-use':
        return 'An account already exists with this email address.';
      case 'weak-password':
        return 'Password is too weak. Please choose at least 6 characters.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
        return 'Sign-in popup was closed before completion.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment before trying again.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'operation-not-allowed':
        if (provider != null && provider.isNotEmpty) {
          return '$provider sign-in is not enabled in Firebase Authentication Console.';
        }
        return 'This sign-in method is not enabled in Firebase Authentication.';
      default:
        return e.message ?? 'Authentication failed (${e.code}).';
    }
  }
}
