import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/responsive/responsive_layout.dart';
import 'core/responsive/responsive_text.dart';
import 'firebase_options.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/onboarding_screen.dart';
import 'screens/dashboard/home_dashboard.dart';
import 'services/auth_service.dart';
import 'services/notification_service.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'theme/theme_provider.dart';

Future<void> main() async {
  runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      Object? initError;
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      } catch (e) {
        initError = e;
      }

      runApp(
        MultiProvider(
          providers: [ChangeNotifierProvider(create: (_) => ThemeProvider())],
          child: SmartQueueApp(firebaseInitError: initError),
        ),
      );
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(
          smartQueueBackgroundMessageHandler,
        );
      }
    },
    (error, stackTrace) {
      debugPrint('Uncaught zone error: $error\n$stackTrace');
    },
  );
}

class SmartQueueApp extends StatelessWidget {
  final Object? firebaseInitError;

  const SmartQueueApp({super.key, this.firebaseInitError});

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        return MaterialApp(
          title: 'SmartQueue',
          debugShowCheckedModeBanner: false,
          themeMode: themeProvider.themeMode,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          builder: (context, child) =>
              ResponsiveTextScale(child: child ?? const SizedBox.shrink()),
          home: firebaseInitError != null
              ? _FirebaseInitErrorScreen(error: firebaseInitError!)
              : const AuthGate(),
        );
      },
    );
  }
}

class _FirebaseInitErrorScreen extends StatelessWidget {
  final Object error;

  const _FirebaseInitErrorScreen({required this.error});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.background,
      body: Center(
        child: ResponsiveCenter.form(
          maxWidth: 460,
          child: Card(
            color: colors.cardBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off_rounded, size: 56, color: colors.error),
                  const SizedBox(height: 16),
                  Text(
                    'Unable to Connect to Firebase',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Please check your network or Firebase configuration and reload the application.\n\nDetails: $error',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _authService = AuthService();
  bool? _seenLocalOnboarding;

  @override
  void initState() {
    super.initState();
    _loadLocalOnboarding();
  }

  Future<void> _loadLocalOnboarding() async {
    final seen = await _authService.hasSeenLocalOnboarding();
    if (!mounted) return;
    setState(() => _seenLocalOnboarding = seen);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authService.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildLoadingScaffold(context);
        }

        final user = snapshot.data;
        if (user == null) {
          if (_seenLocalOnboarding == null) {
            return _buildLoadingScaffold(context);
          }
          if (!_seenLocalOnboarding!) {
            return OnboardingScreen(
              isSignedInUser: false,
              onCompleted: () {
                if (mounted) setState(() => _seenLocalOnboarding = true);
              },
            );
          }
          return const LoginScreen();
        }

        return StreamBuilder<Map<String, dynamic>?>(
          stream: _authService.watchUserProfile(user.uid),
          builder: (context, profileSnap) {
            if (profileSnap.connectionState == ConnectionState.waiting &&
                !profileSnap.hasData) {
              return _buildLoadingScaffold(context);
            }
            final data = profileSnap.data;
            final onboardingDone =
                data?['onboardingCompleted'] == true ||
                (_seenLocalOnboarding == true && data == null);
            if (data != null && data['onboardingCompleted'] == false) {
              return const OnboardingScreen(isSignedInUser: true);
            }
            if (!onboardingDone) {
              return const OnboardingScreen(isSignedInUser: true);
            }
            return const HomeDashboard();
          },
        );
      },
    );
  }

  Widget _buildLoadingScaffold(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: colors.primary),
            const SizedBox(height: 16),
            Text(
              'Loading SmartQueue...',
              style: TextStyle(color: colors.textSecondary, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
