import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:smart_queue/screens/dashboard/home_dashboard.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with TickerProviderStateMixin {
  late AnimationController _entranceController;
  late AnimationController _pulseController;
  late AnimationController _particleController;
  late AnimationController _loadingController;

  late Animation<double> _logoScaleAnim;
  late Animation<double> _logoFadeAnim;
  late Animation<Offset> _taglineSlideAnim;
  late Animation<double> _taglineFadeAnim;
  late Animation<Offset> _cardSlideAnim;
  late Animation<double> _cardFadeAnim;

  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isAnalyzing = false;
  double _buttonScale = 1.0;

  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    
    // Entrance Animations
    _entranceController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
    
    _logoScaleAnim = Tween<double>(begin: 0.8, end: 1.0).animate(CurvedAnimation(parent: _entranceController, curve: const Interval(0.0, 0.5, curve: Curves.easeOutBack)));
    _logoFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _entranceController, curve: const Interval(0.0, 0.5, curve: Curves.easeOut)));
    
    _taglineSlideAnim = Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero).animate(CurvedAnimation(parent: _entranceController, curve: const Interval(0.3, 0.7, curve: Curves.easeOutCubic)));
    _taglineFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _entranceController, curve: const Interval(0.3, 0.7, curve: Curves.easeOut)));
    
    _cardSlideAnim = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(CurvedAnimation(parent: _entranceController, curve: const Interval(0.5, 1.0, curve: Curves.easeOutCubic)));
    _cardFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _entranceController, curve: const Interval(0.5, 1.0, curve: Curves.easeOut)));

    _entranceController.forward();

    // Pulse Animation (every 3 seconds)
    _pulseController = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

    // Background Particle Animation
    _particleController = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

    // Loading State Animation
    _loadingController = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _pulseController.dispose();
    _particleController.dispose();
    _loadingController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    setState(() {
      _isLoading = true;
      _isAnalyzing = true;
    });
    
    // Accelerate particles
    _particleController.duration = const Duration(seconds: 5);
    _particleController.repeat();
    _loadingController.forward();

    await Future.delayed(const Duration(milliseconds: 1500));

    if (!mounted) return;
    
    // Custom Page Transition
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 800),
        pageBuilder: (context, animation, secondaryAnimation) => const HomeDashboard(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          var fade = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut));
          var scale = Tween<double>(begin: 0.95, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));
          var slide = Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));
          
          return FadeTransition(
            opacity: fade,
            child: ScaleTransition(
              scale: scale,
              child: SlideTransition(
                position: slide,
                child: child,
              ),
            ),
          );
        },
      )
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF030B17), // Deep space blue
      body: Stack(
        children: [
          // Background Animations
          _buildAnimatedBackground(),
          
          // Main Content
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildLogoSection(),
                    SizedBox(height: 40),
                    _buildLoginCard(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedBackground() {
    return AnimatedBuilder(
      animation: _particleController,
      builder: (context, child) {
        return CustomPaint(
          size: Size.infinite,
          painter: BackgroundParticlesPainter(
            progress: _particleController.value,
            isAccelerated: _isAnalyzing,
          ),
        );
      },
    );
  }

  Widget _buildLogoSection() {
    return Column(
      children: [
        ScaleTransition(
          scale: _logoScaleAnim,
          child: FadeTransition(
            opacity: _logoFadeAnim,
            child: Hero(
              tag: 'app_logo',
              child: AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  // Pulse effect math
                  double pulse = math.sin(_pulseController.value * math.pi * 2);
                  double glowSpread = 20.0 + (pulse * 15.0);
                  double opacity = 0.5 + (pulse * 0.3);

                  return Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        colors: [Color(0xFF0A84FF), Color(0xFF00D1FF)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF00D1FF).withValues(alpha: opacity.clamp(0.0, 1.0)),
                          blurRadius: glowSpread,
                          spreadRadius: glowSpread * 0.2,
                        ),
                      ],
                    ),
                    child: Center(
                      child: FaIcon(FontAwesomeIcons.qrcode, color: Colors.white, size: 36),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        SizedBox(height: 24),
        FadeTransition(
          opacity: _taglineFadeAnim,
          child: SlideTransition(
            position: _taglineSlideAnim,
            child: Column(
              children: [
                Text(
                  'SmartQueue',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  '“Skip the Queue, Save Your Time”',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 15,
                    letterSpacing: 0.2,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginCard() {
    return FadeTransition(
      opacity: _cardFadeAnim,
      child: SlideTransition(
        position: _cardSlideAnim,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: const Color(0xFF00D1FF).withValues(alpha: _isAnalyzing ? 0.5 : 0.15),
              width: _isAnalyzing ? 2.0 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF00D1FF).withValues(alpha: _isAnalyzing ? 0.2 : 0.05),
                blurRadius: 40,
                spreadRadius: _isAnalyzing ? 10 : 0,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildPhoneField(),
                  SizedBox(height: 20),
                  _buildPasswordField(),
                  SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {},
                      child: Text('Forgot Password?', style: TextStyle(color: Color(0xFF00D1FF), fontWeight: FontWeight.w600, fontSize: 13)),
                    ),
                  ),
                  SizedBox(height: 24),
                  _buildContinueButton(),
                  if (_isAnalyzing) ...[
                    SizedBox(height: 16),
                    FadeTransition(
                      opacity: CurvedAnimation(parent: _loadingController, curve: Curves.easeIn),
                      child: Center(
                        child: Text(
                          'Analyzing Smart Queue Access...',
                          style: TextStyle(color: Color(0xFF00D1FF), fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: 0.5),
                        ),
                      ),
                    ),
                  ],
                  SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(child: Divider(color: Colors.white.withValues(alpha: 0.1))),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text('OR', style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                      Expanded(child: Divider(color: Colors.white.withValues(alpha: 0.1))),
                    ],
                  ),
                  SizedBox(height: 24),
                  _buildGoogleButton(),
                  SizedBox(height: 16),
                  Center(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeDashboard())),
                      child: Text('Continue as Guest', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w500)),
                    ),
                  ),
                  _buildDemoCredentials(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhoneField() {
    return _CustomTextField(
      controller: _phoneController,
      hint: 'Phone Number',
      icon: FontAwesomeIcons.phone,
      keyboardType: TextInputType.phone,
    );
  }

  Widget _buildPasswordField() {
    return _CustomTextField(
      controller: _passwordController,
      hint: 'Password',
      icon: FontAwesomeIcons.lock,
      isPassword: true,
      obscureText: _obscurePassword,
      onToggleVisibility: () => setState(() => _obscurePassword = !_obscurePassword),
    );
  }

  Widget _buildContinueButton() {
    return GestureDetector(
      onTapDown: (_) => setState(() => _buttonScale = 0.95),
      onTapUp: (_) {
        setState(() => _buttonScale = 1.0);
        if (!_isLoading) _handleLogin();
      },
      onTapCancel: () => setState(() => _buttonScale = 1.0),
      child: AnimatedScale(
        scale: _buttonScale,
        duration: const Duration(milliseconds: 100),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_isLoading ? 28 : 16),
            gradient: LinearGradient(
              colors: [Color(0xFF0A84FF), Color(0xFF00D1FF)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF00D1FF).withValues(alpha: 0.4),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Center(
            child: _isLoading
                ? SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  )
                : Text(
                    'Continue',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildGoogleButton() {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {},
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FaIcon(FontAwesomeIcons.google, color: Colors.grey[800], size: 20),
              SizedBox(width: 12),
              Text('Sign in with Google', style: TextStyle(color: Colors.grey[800], fontSize: 15, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDemoCredentials() {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        title: Text('Demo Credentials', style: TextStyle(color: Colors.white54, fontSize: 12)),
        childrenPadding: EdgeInsets.zero,
        iconColor: Colors.white54,
        collapsedIconColor: Colors.white54,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(8)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Phone: +1 234 567 8900', style: TextStyle(color: Colors.white70, fontSize: 12)),
                SizedBox(height: 4),
                Text('Password: demo', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          )
        ],
      ),
    );
  }
}

class _CustomTextField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool isPassword;
  final bool obscureText;
  final VoidCallback? onToggleVisibility;
  final TextInputType keyboardType;

  const _CustomTextField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.isPassword = false,
    this.obscureText = false,
    this.onToggleVisibility,
    this.keyboardType = TextInputType.text,
  });

  @override
  State<_CustomTextField> createState() => _CustomTextFieldState();
}

class _CustomTextFieldState extends State<_CustomTextField> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (focused) => setState(() => _isFocused = focused),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: _isFocused ? 0.08 : 0.03),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isFocused ? const Color(0xFF00D1FF) : Colors.white.withValues(alpha: 0.1),
            width: _isFocused ? 1.5 : 1.0,
          ),
        ),
        child: TextFormField(
          controller: widget.controller,
          obscureText: widget.isPassword && widget.obscureText,
          keyboardType: widget.keyboardType,
          style: TextStyle(color: Colors.white, fontSize: 15),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3), fontSize: 14),
            prefixIcon: Icon(widget.icon, color: _isFocused ? const Color(0xFF00D1FF) : Colors.white.withValues(alpha: 0.5), size: 18),
            suffixIcon: widget.isPassword
                ? IconButton(
                    icon: Icon(
                      widget.obscureText ? Icons.visibility_off : Icons.visibility,
                      color: Colors.white.withValues(alpha: 0.5),
                      size: 20,
                    ),
                    onPressed: widget.onToggleVisibility,
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 18),
          ),
        ),
      ),
    );
  }
}

class BackgroundParticlesPainter extends CustomPainter {
  final double progress;
  final bool isAccelerated;

  BackgroundParticlesPainter({required this.progress, this.isAccelerated = false});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Blobs
    _drawBlob(canvas, size, const Offset(0.2, 0.2), 0.4, const Color(0xFF00D1FF).withValues(alpha: 0.15));
    _drawBlob(canvas, size, const Offset(0.8, 0.7), 0.5, const Color(0xFF0A84FF).withValues(alpha: 0.15));
    _drawBlob(canvas, size, const Offset(0.9, 0.1), 0.3, const Color(0xFF00F0FF).withValues(alpha: 0.1));

    // Particles (simulated with mathematical offset based on progress)
    final random = math.Random(42); // Seeded for consistency
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.3)..style = PaintingStyle.fill;
    
    for (int i = 0; i < 50; i++) {
      double startX = random.nextDouble() * size.width;
      double startY = random.nextDouble() * size.height;
      double speed = random.nextDouble() * 2 + 1;
      
      double currentY = startY - (progress * size.height * speed);
      // Loop around
      currentY = currentY % size.height;
      if (currentY < 0) currentY += size.height;

      double waveX = math.sin((progress * math.pi * 2) + (i * 0.5)) * 20;

      canvas.drawCircle(Offset(startX + waveX, currentY), random.nextDouble() * 2 + 1, paint);
    }
    
    // AI Network Lines (subtle)
    final linePaint = Paint()
      ..color = const Color(0xFF00D1FF).withValues(alpha: 0.05)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
      
    double lineY = (size.height * 1.5) - (progress * size.height * 2);
    if (lineY > 0 && lineY < size.height) {
        canvas.drawLine(Offset(0, lineY), Offset(size.width, lineY + 100), linePaint);
        canvas.drawLine(Offset(0, lineY + 50), Offset(size.width, lineY - 50), linePaint);
    }
  }

  void _drawBlob(Canvas canvas, Size size, Offset relativePos, double relativeRadius, Color color) {
    final center = Offset(size.width * relativePos.dx, size.height * relativePos.dy);
    final radius = size.shortestSide * relativeRadius;
    
    // Animate blob slightly based on progress
    double animOffset = math.sin(progress * math.pi * 2) * 20;

    final paint = Paint()
      ..color = color
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 100);

    canvas.drawCircle(Offset(center.dx + animOffset, center.dy - animOffset), radius, paint);
  }

  @override
  bool shouldRepaint(covariant BackgroundParticlesPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.isAccelerated != isAccelerated;
  }
}
