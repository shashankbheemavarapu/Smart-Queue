import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'firebase_options.dart';

class FirebaseService {
  static Future<void> initialize() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      if (kDebugMode) {
        print('Firebase initialized successfully.');
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error initializing Firebase: $e');
        // Note: In development with placeholder options, this might fail on real devices, 
        // but it will allow the UI and services to be structured safely.
      }
    }
  }
}
