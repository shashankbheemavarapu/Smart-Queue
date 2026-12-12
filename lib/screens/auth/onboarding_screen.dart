import 'package:flutter/material.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/services/auth_service.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/widgets/glowing_button.dart';
import 'package:smart_queue/screens/auth/login_screen.dart';

class OnboardingScreen extends StatefulWidget {
  final bool isSignedInUser;
  final VoidCallback? onCompleted;

  const OnboardingScreen({
    super.key,
    this.isSignedInUser = false,
    this.onCompleted,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  final List<OnboardingData> _pages = [
    OnboardingData(
      title: 'Real-time Hospital Queues',
      description:
          'Book appointments and track live queue status at nearby hospitals to save precious time.',
      icon: FontAwesomeIcons.hospitalUser,
    ),
    OnboardingData(
      title: 'Smart Temple Darshan',
      description:
          'Check crowd levels and book digital tokens for VIP or free darshan at popular temples.',
      icon: FontAwesomeIcons.om,
    ),
    OnboardingData(
      title: 'Hassle-free Govt Offices',
      description:
          'Generate tokens for government services and track your turn from anywhere.',
      icon: FontAwesomeIcons.buildingColumns,
    ),
    OnboardingData(
      title: 'Restaurant Waiting',
      description:
          'Join the waitlist for top restaurants and get notified when your table is ready.',
      icon: FontAwesomeIcons.utensils,
    ),
    OnboardingData(
      title: 'Bus Pass Centers',
      description:
          'Skip the long lines. Book your slot for bus pass renewal with our digital token system.',
      icon: FontAwesomeIcons.bus,
    ),
    OnboardingData(
      title: 'AI Queue Prediction',
      description:
          'Our AI analyzes crowd patterns to recommend the best time to visit any service.',
      icon: FontAwesomeIcons.brain,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Background Gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  context.colors.background,
                  context.colors.cardBackground,
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),

          SafeArea(
            child: ResponsiveCenter(
              maxWidth: 680,
              applyHorizontalPadding: false,
              child: Column(
                children: [
                  // Skip Button
                  Align(
                    alignment: Alignment.topRight,
                    child: TextButton(
                      onPressed: () => _navigateToLogin(),
                      child: Text(
                        'Skip',
                        style: TextStyle(
                          color: context.colors.textSecondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),

                  // Page View
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      onPageChanged: (index) {
                        setState(() {
                          _currentPage = index;
                        });
                      },
                      itemCount: _pages.length,
                      itemBuilder: (context, index) {
                        return _buildPage(_pages[index]);
                      },
                    ),
                  ),

                  // Bottom Controls
                  Padding(
                    padding: const EdgeInsets.all(32.0),
                    child: Column(
                      children: [
                        SmoothPageIndicator(
                          controller: _controller,
                          count: _pages.length,
                          effect: ExpandingDotsEffect(
                            activeDotColor: context.colors.primary,
                            dotColor: context.colors.iceBlue,
                            dotHeight: 8,
                            dotWidth: 8,
                            expansionFactor: 4,
                          ),
                        ),
                        SizedBox(height: 32),
                        GlowingButton(
                          text: _currentPage == _pages.length - 1
                              ? 'Get Started'
                              : 'Next',
                          onPressed: () {
                            if (_currentPage == _pages.length - 1) {
                              _navigateToLogin();
                            } else {
                              _controller.nextPage(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeIn,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPage(OnboardingData data) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Illustration / Icon container
          Container(
            height: 240,
            width: double.infinity,
            decoration: BoxDecoration(
              color: context.colors.cardBackground,
              borderRadius: BorderRadius.circular(40),
              boxShadow: [
                BoxShadow(
                  color: context.colors.primary.withOpacity(0.08),
                  blurRadius: 40,
                  spreadRadius: 10,
                  offset: const Offset(0, 20),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Glowing background effect
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.colors.iceBlue.withOpacity(0.5),
                  ),
                ),
                Icon(data.icon, size: 80, color: context.colors.primary),
              ],
            ),
          ),
          SizedBox(height: 48),

          Text(
            data.title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              fontSize: 26,
            ),
          ),
          SizedBox(height: 16),
          Text(
            data.description,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: context.colors.textSecondary,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _navigateToLogin() async {
    final authService = AuthService();
    if (widget.isSignedInUser) {
      try {
        await authService.completeOnboardingForUser();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save onboarding state: $e')),
          );
        }
      }
      widget.onCompleted?.call();
      return;
    }

    await authService.markLocalOnboardingSeen();
    if (!mounted) return;
    if (widget.onCompleted != null) {
      widget.onCompleted!();
      return;
    }
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }
}

class OnboardingData {
  final String title;
  final String description;
  final IconData icon;

  OnboardingData({
    required this.title,
    required this.description,
    required this.icon,
  });
}
