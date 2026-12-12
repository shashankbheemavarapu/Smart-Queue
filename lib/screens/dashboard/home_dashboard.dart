import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/services/notification_service.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/theme/theme_provider.dart';
import 'package:smart_queue/widgets/glass_card.dart';
import 'package:smart_queue/screens/dashboard/dashboard_view.dart';
import 'package:smart_queue/screens/services/bus_pass_screen.dart';
import 'package:smart_queue/screens/services/services_screen.dart';
import 'package:smart_queue/screens/tracking/live_queue_tracking_screen.dart';
import 'package:smart_queue/screens/dashboard/analytics_dashboard.dart';
import 'package:smart_queue/screens/dashboard/profile_screen.dart';
import 'package:smart_queue/widgets/queue_bot_assistant_sheet.dart';

class HomeDashboard extends StatefulWidget {
  const HomeDashboard({super.key});

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  int _currentIndex = 0;
  StreamSubscription<NotificationPayload>? _notifSub;
  StreamSubscription<NotificationTapEvent>? _tapSub;

  @override
  void initState() {
    super.initState();
    if (Firebase.apps.isNotEmpty) {
      NotificationService.instance.initialize().then((_) {
        if (!mounted) return;
        final pending = NotificationService.instance.takePendingTap();
        if (pending != null) {
          _handleNotificationTap(pending);
        }
      });
      _notifSub = NotificationService.instance.messages.listen((payload) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${payload.title}: ${payload.body}'),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'View',
              onPressed: () {
                _handleNotificationTap(
                  NotificationTapEvent(
                    kind: payload.kind,
                    placeId: payload.placeId,
                    tokenId: payload.tokenId,
                  ),
                );
              },
            ),
          ),
        );
      });
      _tapSub = NotificationService.instance.onTap.listen((event) {
        if (!mounted) return;
        _handleNotificationTap(event);
      });
    }
  }

  void _handleNotificationTap(NotificationTapEvent event) {
    if (!mounted) return;
    final kind = event.kind.toLowerCase();
    if (kind == 'bus_pass_renewal') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BusPassScreen()),
      );
      return;
    }
    if (kind.contains('appointment')) {
      setState(() => _currentIndex = 4);
      return;
    }
    // Queue / token notifications navigate to Live Queue Tracking.
    setState(() => _currentIndex = 2);
    final placeId = event.placeId;
    if (placeId != null && placeId.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LiveQueueTrackingScreen(placeId: placeId),
        ),
      );
    }
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _tapSub?.cancel();
    super.dispose();
  }

  final List<Widget> _pages = [
    const DashboardView(),
    const ServicesScreen(),
    const LiveQueueTrackingScreen(),
    const AnalyticsDashboard(),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final isMobile = context.isMobile;
    final isDesktop = context.isDesktop;

    if (isMobile) {
      return Scaffold(
        backgroundColor: context.colors.background,
        extendBody: true,
        body: _pages[_currentIndex],
        bottomNavigationBar: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: GlassCard(
            padding: const EdgeInsets.symmetric(
              horizontal: 10.0,
              vertical: 8.0,
            ),
            child: SafeArea(
              bottom: false,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildNavItem(0, FontAwesomeIcons.house, 'Home'),
                    _buildNavItem(
                      1,
                      FontAwesomeIcons.magnifyingGlass,
                      'Services',
                    ),
                    _buildNavItem(2, FontAwesomeIcons.squarePlus, 'Book'),
                    _buildNavItem(3, FontAwesomeIcons.chartSimple, 'Analytics'),
                    _buildNavItem(4, FontAwesomeIcons.user, 'Profile'),
                  ],
                ),
              ),
            ),
          ),
        ),
        floatingActionButton: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFF00D1FF), Color(0xFF0A84FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF00D1FF).withValues(alpha: 0.5),
                blurRadius: 15,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: FloatingActionButton(
            onPressed: _showAIAssistant,
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: const FaIcon(
              FontAwesomeIcons.wandMagicSparkles,
              color: Colors.white,
            ),
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      );
    }

    return Scaffold(
      backgroundColor: context.colors.background,
      extendBody: false,
      body: Row(
        children: [
          _buildSideNavigation(context, isDesktop: isDesktop),
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: Theme.of(context).dividerColor,
          ),
          Expanded(
            child: ResponsiveCenter(
              maxWidth: 1200,
              applyHorizontalPadding: false,
              child: _pages[_currentIndex],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSideNavigation(BuildContext context, {required bool isDesktop}) {
    final colors = context.colors;
    return SizedBox(
      width: isDesktop ? 240 : 88,
      child: Material(
        color: colors.cardBackground,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 20 : 12,
                  vertical: 20,
                ),
                child: Row(
                  mainAxisAlignment: isDesktop
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: colors.primaryGradient,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: FaIcon(
                          FontAwesomeIcons.qrcode,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                    if (isDesktop) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'SmartQueue',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: IntrinsicHeight(
                    child: NavigationRail(
                      extended: isDesktop,
                      minExtendedWidth: 240,
                      minWidth: 88,
                      backgroundColor: Colors.transparent,
                      labelType: isDesktop
                          ? NavigationRailLabelType.none
                          : NavigationRailLabelType.all,
                      selectedIndex: _currentIndex,
                      onDestinationSelected: (index) {
                        setState(() => _currentIndex = index);
                      },
                      selectedIconTheme: IconThemeData(color: colors.primary),
                      unselectedIconTheme: IconThemeData(
                        color: colors.textSecondary,
                      ),
                      selectedLabelTextStyle: TextStyle(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                      unselectedLabelTextStyle: TextStyle(
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                      indicatorColor: colors.primary.withValues(alpha: 0.12),
                      destinations: const [
                        NavigationRailDestination(
                          icon: FaIcon(FontAwesomeIcons.house, size: 18),
                          label: Text('Home'),
                        ),
                        NavigationRailDestination(
                          icon: FaIcon(
                            FontAwesomeIcons.magnifyingGlass,
                            size: 18,
                          ),
                          label: Text('Services'),
                        ),
                        NavigationRailDestination(
                          icon: FaIcon(FontAwesomeIcons.squarePlus, size: 18),
                          label: Text('Book'),
                        ),
                        NavigationRailDestination(
                          icon: FaIcon(FontAwesomeIcons.chartSimple, size: 18),
                          label: Text('Analytics'),
                        ),
                        NavigationRailDestination(
                          icon: FaIcon(FontAwesomeIcons.user, size: 18),
                          label: Text('Profile'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Divider(height: 1, color: Theme.of(context).dividerColor),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 16 : 8,
                  vertical: 12,
                ),
                child: Column(
                  children: [
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: SizedBox(
                        width: double.infinity,
                        child: isDesktop
                            ? ElevatedButton.icon(
                                onPressed: _showAIAssistant,
                                icon: const FaIcon(
                                  FontAwesomeIcons.wandMagicSparkles,
                                  size: 16,
                                ),
                                label: const Text('Ask QueueBot'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: colors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              )
                            : IconButton(
                                tooltip: 'Ask QueueBot',
                                onPressed: _showAIAssistant,
                                icon: FaIcon(
                                  FontAwesomeIcons.wandMagicSparkles,
                                  color: colors.primary,
                                  size: 18,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Consumer<ThemeProvider>(
                      builder: (context, themeProvider, _) {
                        final isDark =
                            themeProvider.themeMode == ThemeMode.dark;
                        if (!isDesktop) {
                          return IconButton(
                            tooltip: isDark ? 'Light Mode' : 'Dark Mode',
                            onPressed: () => themeProvider.setTheme(
                              isDark ? ThemeMode.light : ThemeMode.dark,
                            ),
                            icon: Icon(
                              isDark
                                  ? FontAwesomeIcons.sun
                                  : FontAwesomeIcons.moon,
                              color: colors.textSecondary,
                              size: 18,
                            ),
                          );
                        }
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => themeProvider.setTheme(
                            isDark ? ThemeMode.light : ThemeMode.dark,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isDark
                                      ? FontAwesomeIcons.sun
                                      : FontAwesomeIcons.moon,
                                  size: 16,
                                  color: colors.textSecondary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    isDark ? 'Dark Mode' : 'Light Mode',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Switch(
                                  value: isDark,
                                  onChanged: (val) => themeProvider.setTheme(
                                    val ? ThemeMode.dark : ThemeMode.light,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAIAssistant() {
    QueueBotAssistantSheet.show(context);
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final bool isActive = _currentIndex == index;

    return GestureDetector(
      onTap: () {
        setState(() {
          _currentIndex = index;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: EdgeInsets.symmetric(
          horizontal: isActive ? 16 : 12,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFF0EA5E9) : Colors.transparent,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FaIcon(
              icon,
              size: 20,
              color: isActive ? Colors.white : const Color(0xFF94A3B8),
            ),
            if (isActive) ...[
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
