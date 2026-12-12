import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_queue/core/responsive/responsive_text.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/models/place_details.dart';
import 'package:smart_queue/models/restaurant_mock.dart';
import 'package:smart_queue/models/temple_booking_mock.dart';
import 'package:smart_queue/screens/auth/login_screen.dart';
import 'package:smart_queue/screens/auth/splash_screen.dart';
import 'package:smart_queue/screens/dashboard/home_dashboard.dart';
import 'package:smart_queue/screens/dashboard/profile_screen.dart';
import 'package:smart_queue/screens/search/search_results_screen.dart';
import 'package:smart_queue/screens/services/appointment_booking_screen.dart';
import 'package:smart_queue/screens/services/digital_smart_token_wallet_screen.dart';
import 'package:smart_queue/screens/services/hospital_details_screen.dart';
import 'package:smart_queue/screens/services/restaurant_details_screen.dart';
import 'package:smart_queue/screens/services/services_screen.dart';
import 'package:smart_queue/screens/services/temple_booking_dashboard_screen.dart';
import 'package:smart_queue/screens/services/temple_details_screen.dart';
import 'package:smart_queue/screens/tracking/live_queue_tracking_screen.dart';
import 'package:smart_queue/theme/app_theme.dart';
import 'package:smart_queue/theme/theme_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const widths = [360.0, 768.0, 1280.0, 1920.0];

  final samplePlace = NearbyPlace(
    placeId: '1',
    name: 'Apollo Speciality Hospital',
    address: 'Vanagaram Rd, Chennai',
    latitude: 13.0645,
    longitude: 80.1565,
    rating: 4.7,
    userRatingsTotal: 120,
    openNow: true,
    category: 'Hospitals',
    avgWaitMinutes: 18,
    distanceInKm: 2.4,
  );

  Future<void> pumpResponsiveWidget(
    WidgetTester tester, {
    required Widget child,
    required double width,
    ThemeMode themeMode = ThemeMode.light,
    double textScale = 1.0,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;

    final errors = <FlutterErrorDetails>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
    };

    try {
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ThemeProvider(),
          child: MaterialApp(
            themeMode: themeMode,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            builder: (context, widget) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: ResponsiveTextScale(
                child: widget ?? const SizedBox.shrink(),
              ),
            ),
            home: child,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    } finally {
      FlutterError.onError = previousOnError;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    final overflowErrors = errors
        .where((e) => e.exceptionAsString().contains('overflowed'))
        .toList();
    expect(
      overflowErrors,
      isEmpty,
      reason:
          'Overflow detected at width $width (theme=$themeMode, scale=$textScale): '
          '${overflowErrors.map((e) => e.exceptionAsString()).join('\n')}',
    );
  }

  group('HomeDashboard navigation chrome breakpoints', () {
    testWidgets('switches bottom nav, collapsed rail, and extended sidebar', (
      tester,
    ) async {
      await pumpResponsiveWidget(
        tester,
        child: const HomeDashboard(key: ValueKey('w360')),
        width: 360,
      );
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);

      await pumpResponsiveWidget(
        tester,
        child: const HomeDashboard(key: ValueKey('w768')),
        width: 768,
      );
      expect(find.byType(FloatingActionButton), findsNothing);
      final tabletRail = tester.widget<NavigationRail>(
        find.byType(NavigationRail),
      );
      expect(tabletRail.extended, isFalse);

      await pumpResponsiveWidget(
        tester,
        child: const HomeDashboard(key: ValueKey('w1280')),
        width: 1280,
      );
      final desktopRail = tester.widget<NavigationRail>(
        find.byType(NavigationRail),
      );
      expect(desktopRail.extended, isTrue);

      await pumpResponsiveWidget(
        tester,
        child: const HomeDashboard(key: ValueKey('w1920')),
        width: 1920,
      );
      final wideRail = tester.widget<NavigationRail>(
        find.byType(NavigationRail),
      );
      expect(wideRail.extended, isTrue);
    });
  });

  group('No overflow across widths, dark mode, and 150% text scale', () {
    for (final width in widths) {
      testWidgets('Screens render without overflow at width $width', (
        tester,
      ) async {
        await pumpResponsiveWidget(
          tester,
          child: const SplashScreen(),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );
        // Unmount before 3s timer fires to verify dispose cancels timer cleanly
        await pumpResponsiveWidget(
          tester,
          child: const SizedBox.shrink(),
          width: width,
        );

        await pumpResponsiveWidget(
          tester,
          child: const LoginScreen(),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );

        await pumpResponsiveWidget(
          tester,
          child: HospitalDetailsScreen(place: samplePlace),
          width: width,
          themeMode: ThemeMode.light,
          textScale: 1.5,
        );

        await pumpResponsiveWidget(
          tester,
          child: TempleDetailsScreen(temple: mockTemples.first),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );

        await pumpResponsiveWidget(
          tester,
          child: RestaurantDetailsScreen(restaurant: mockRestaurants.first),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );

        await pumpResponsiveWidget(
          tester,
          child: const TempleBookingDashboardScreen(),
          width: width,
          themeMode: ThemeMode.light,
          textScale: 1.5,
        );
        await tester.pump(const Duration(seconds: 1));

        await pumpResponsiveWidget(
          tester,
          child: AppointmentBookingScreen(
            place: PlaceDetails.fromNearbyPlace(samplePlace),
          ),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );

        await pumpResponsiveWidget(
          tester,
          child: const LiveQueueTrackingScreen(
            hospitalId: 1,
            tokenCode: 'A-43',
          ),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );

        await pumpResponsiveWidget(
          tester,
          child: const DigitalSmartTokenWalletScreen(),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );

        await pumpResponsiveWidget(
          tester,
          child: const SearchResultsScreen(),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );

        await pumpResponsiveWidget(
          tester,
          child: const Scaffold(body: ServicesScreen()),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );

        await pumpResponsiveWidget(
          tester,
          child: const ProfileScreen(),
          width: width,
          themeMode: ThemeMode.dark,
          textScale: 1.5,
        );
      });
    }
  });
}
