import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/screens/auth/signup_screen.dart';
import 'package:smart_queue/services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  final AuthService? authService;

  const LoginScreen({super.key, this.authService});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  static const String _demoEmail = 'demo@smartqueue.app';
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

  late final AuthService _authService;
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();

    // Entrance Animations
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _logoScaleAnim = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOutBack),
      ),
    );
    _logoFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );

    _taglineSlideAnim =
        Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.3, 0.7, curve: Curves.easeOutCubic),
          ),
        );
    _taglineFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.3, 0.7, curve: Curves.easeOut),
      ),
    );

    _cardSlideAnim =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.5, 1.0, curve: Curves.easeOutCubic),
          ),
        );
    _cardFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.5, 1.0, curve: Curves.easeOut),
      ),
    );

    _entranceController.forward();

    // Pulse Animation (every 3 seconds)
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();

    // Background Particle Animation
    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    // Loading State Animation
    _loadingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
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
    final email = _phoneController.text.trim();
    final password = _passwordController.text;
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

    if (email.isEmpty || !emailRegex.hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid email address.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password must be at least 6 characters.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _isAnalyzing = true;
    });

    _particleController.duration = const Duration(seconds: 5);
    _particleController.repeat();
    _loadingController.forward();

    try {
      await _authService.signInWithEmail(email, password);
      if (!mounted) return;
      _resetLoadingVisuals();
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (!mounted) return;
      _resetLoadingVisuals();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.redAccent),
      );
    } catch (e) {
      if (!mounted) return;
      _resetLoadingVisuals();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sign in failed: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _resetLoadingVisuals() {
    setState(() {
      _isLoading = false;
      _isAnalyzing = false;
    });
    _particleController.duration = const Duration(seconds: 20);
    _particleController.repeat();
    _loadingController.reverse();
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _isAnalyzing = true;
    });
    try {
      await _authService.signInWithGoogle();
      if (!mounted) return;
      _resetLoadingVisuals();
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (!mounted) return;
      _resetLoadingVisuals();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.redAccent),
      );
    } catch (e) {
      if (!mounted) return;
      _resetLoadingVisuals();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Google sign-in failed: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _handleGuestSignIn() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _isAnalyzing = true;
    });
    try {
      await _authService.signInAsGuest();
      if (!mounted) return;
      _resetLoadingVisuals();
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (!mounted) return;
      _resetLoadingVisuals();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.redAccent),
      );
    } catch (e) {
      if (!mounted) return;
      _resetLoadingVisuals();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Guest sign-in failed: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _handleDemoSignIn() async {
    _phoneController.text = _demoEmail;
    final demoPasswordCtrl = TextEditingController();
    bool obscureDemo = true;
    String? inlineError;

    final String? enteredPassword = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          void submitDialog() {
            final value = demoPasswordCtrl.text;
            if (value.length < 6) {
              setDialogState(() {
                inlineError = 'Password must be at least 6 characters.';
              });
              return;
            }
            Navigator.pop(dialogContext, value);
          }

          return AlertDialog(
            title: const Text('Demo Account Sign-In'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Development/testing sign-in for $_demoEmail (standard user access without staff or admin privileges).',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: demoPasswordCtrl,
                    obscureText: obscureDemo,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => submitDialog(),
                    decoration: InputDecoration(
                      labelText: 'Demo Account Password',
                      errorText: inlineError,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: obscureDemo
                            ? 'Show password'
                            : 'Hide password',
                        icon: Icon(
                          obscureDemo
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () => setDialogState(() {
                          obscureDemo = !obscureDemo;
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Fill Email Only'),
              ),
              ElevatedButton(
                onPressed: submitDialog,
                child: const Text('Sign In'),
              ),
            ],
          );
        },
      ),
    );

    demoPasswordCtrl.dispose();
    if (!mounted || enteredPassword == null) return;
    _passwordController.text = enteredPassword;
    await _handleLogin();
  }

  Future<void> _showForgotPasswordDialog() async {
    final resetCtrl = TextEditingController(text: _phoneController.text.trim());
    bool isSending = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Reset Password'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Enter your account email and we will send a password reset link.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: resetCtrl,
                    keyboardType: TextInputType.emailAddress,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Email Address',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSending
                    ? null
                    : () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: isSending
                    ? null
                    : () async {
                        final email = resetCtrl.text.trim();
                        final valid = RegExp(
                          r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                        ).hasMatch(email);
                        if (!valid) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Please enter a valid email address.',
                              ),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                          return;
                        }
                        setDialogState(() => isSending = true);
                        try {
                          await _authService.sendPasswordReset(email);
                          if (!mounted) return;
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Password reset email sent to $email.',
                              ),
                              backgroundColor: Colors.green,
                            ),
                          );
                        } on AuthException catch (e) {
                          if (!mounted) return;
                          setDialogState(() => isSending = false);
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text(e.message),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                        }
                      },
                child: isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Send Link'),
              ),
            ],
          );
        },
      ),
    );
    resetCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.isDesktop;

    return Scaffold(
      backgroundColor: const Color(0xFF030B17), // Deep space blue
      body: Stack(
        children: [
          // Background Animations
          _buildAnimatedBackground(),

          // Main Content
          SafeArea(
            child: isDesktop
                ? ResponsiveCenter(
                    maxWidth: 1200,
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: _buildDesktopBrandPanel(),
                          ),
                        ),
                        const SizedBox(width: 32),
                        Expanded(
                          flex: 5,
                          child: Center(
                            child: DesktopScrollbar(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 32,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 420,
                                  ),
                                  child: _buildLoginCard(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 40,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildLogoSection(),
                            const SizedBox(height: 40),
                            _buildLoginCard(),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopBrandPanel() {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0A84FF).withValues(alpha: 0.22),
            const Color(0xFF00D1FF).withValues(alpha: 0.08),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: const Color(0xFF00D1FF).withValues(alpha: 0.25),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLogoSection(alignLeft: true),
            const SizedBox(height: 32),
            Text(
              'Real-time queue intelligence across hospitals, temples, dining & civic services.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 16,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 28),
            _buildBrandHighlight(
              FontAwesomeIcons.bolt,
              'Instant digital smart tokens & QR passes',
            ),
            const SizedBox(height: 14),
            _buildBrandHighlight(
              FontAwesomeIcons.clock,
              'Live wait-time tracking & AI crowd forecasts',
            ),
            const SizedBox(height: 14),
            _buildBrandHighlight(
              FontAwesomeIcons.locationDot,
              'Nearby discovery powered by OpenStreetMap',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandHighlight(IconData icon, String text) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF00D1FF).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: FaIcon(icon, color: const Color(0xFF00D1FF), size: 16),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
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

  Widget _buildLogoSection({bool alignLeft = false}) {
    return Column(
      crossAxisAlignment: alignLeft
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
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
                          color: const Color(
                            0xFF00D1FF,
                          ).withValues(alpha: opacity.clamp(0.0, 1.0)),
                          blurRadius: glowSpread,
                          spreadRadius: glowSpread * 0.2,
                        ),
                      ],
                    ),
                    child: Center(
                      child: FaIcon(
                        FontAwesomeIcons.qrcode,
                        color: Colors.white,
                        size: 36,
                      ),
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
              color: const Color(
                0xFF00D1FF,
              ).withValues(alpha: _isAnalyzing ? 0.5 : 0.15),
              width: _isAnalyzing ? 2.0 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(
                  0xFF00D1FF,
                ).withValues(alpha: _isAnalyzing ? 0.2 : 0.05),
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
                      onPressed: _isLoading ? null : _showForgotPasswordDialog,
                      child: Text(
                        'Forgot Password?',
                        style: TextStyle(
                          color: Color(0xFF00D1FF),
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 24),
                  _buildContinueButton(),
                  if (_isAnalyzing) ...[
                    SizedBox(height: 16),
                    FadeTransition(
                      opacity: CurvedAnimation(
                        parent: _loadingController,
                        curve: Curves.easeIn,
                      ),
                      child: Center(
                        child: Text(
                          'Analyzing Smart Queue Access...',
                          style: TextStyle(
                            color: Color(0xFF00D1FF),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                  SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Divider(
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'OR',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.4),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Divider(
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 24),
                  _buildGoogleButton(),
                  SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    runSpacing: 2,
                    children: [
                      TextButton(
                        onPressed: _isLoading ? null : _handleGuestSignIn,
                        child: const Text(
                          'Continue as Guest',
                          style: TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (kDebugMode) ...[
                        Text(
                          '•',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        TextButton(
                          onPressed: _isLoading ? null : _handleDemoSignIn,
                          child: const Text(
                            'Try demo account',
                            style: TextStyle(
                              color: Color(0xFF00D1FF),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'New to SmartQueue? ',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 13,
                        ),
                      ),
                      TextButton(
                        onPressed: _isLoading
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const SignupScreen(),
                                  ),
                                );
                              },
                        child: const Text(
                          'Create account',
                          style: TextStyle(
                            color: Color(0xFF00D1FF),
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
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
      hint: 'Email Address',
      icon: FontAwesomeIcons.envelope,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
    );
  }

  Widget _buildPasswordField() {
    return _CustomTextField(
      controller: _passwordController,
      hint: 'Password',
      icon: FontAwesomeIcons.lock,
      isPassword: true,
      obscureText: _obscurePassword,
      onToggleVisibility: () =>
          setState(() => _obscurePassword = !_obscurePassword),
      textInputAction: TextInputAction.done,
      onSubmitted: (_) {
        if (!_isLoading) _handleLogin();
      },
    );
  }

  Widget _buildContinueButton() {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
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
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : Text(
                      'Continue',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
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
          onTap: _isLoading ? null : _handleGoogleSignIn,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FaIcon(
                  FontAwesomeIcons.google,
                  color: Colors.grey[800],
                  size: 20,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'Sign in with Google',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.grey[800],
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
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
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;

  const _CustomTextField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.isPassword = false,
    this.obscureText = false,
    this.onToggleVisibility,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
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
            color: _isFocused
                ? const Color(0xFF00D1FF)
                : Colors.white.withValues(alpha: 0.1),
            width: _isFocused ? 1.5 : 1.0,
          ),
        ),
        child: TextFormField(
          controller: widget.controller,
          obscureText: widget.isPassword && widget.obscureText,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          onFieldSubmitted: widget.onSubmitted,
          style: TextStyle(color: Colors.white, fontSize: 15),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.3),
              fontSize: 14,
            ),
            prefixIcon: Icon(
              widget.icon,
              color: _isFocused
                  ? const Color(0xFF00D1FF)
                  : Colors.white.withValues(alpha: 0.5),
              size: 18,
            ),
            suffixIcon: widget.isPassword
                ? IconButton(
                    icon: Icon(
                      widget.obscureText
                          ? Icons.visibility_off
                          : Icons.visibility,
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

  BackgroundParticlesPainter({
    required this.progress,
    this.isAccelerated = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Blobs
    _drawBlob(
      canvas,
      size,
      const Offset(0.2, 0.2),
      0.4,
      const Color(0xFF00D1FF).withValues(alpha: 0.15),
    );
    _drawBlob(
      canvas,
      size,
      const Offset(0.8, 0.7),
      0.5,
      const Color(0xFF0A84FF).withValues(alpha: 0.15),
    );
    _drawBlob(
      canvas,
      size,
      const Offset(0.9, 0.1),
      0.3,
      const Color(0xFF00F0FF).withValues(alpha: 0.1),
    );

    // Particles (simulated with mathematical offset based on progress)
    final random = math.Random(42); // Seeded for consistency
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;

    for (int i = 0; i < 50; i++) {
      double startX = random.nextDouble() * size.width;
      double startY = random.nextDouble() * size.height;
      double speed = random.nextDouble() * 2 + 1;

      double currentY = startY - (progress * size.height * speed);
      // Loop around
      currentY = currentY % size.height;
      if (currentY < 0) currentY += size.height;

      double waveX = math.sin((progress * math.pi * 2) + (i * 0.5)) * 20;

      canvas.drawCircle(
        Offset(startX + waveX, currentY),
        random.nextDouble() * 2 + 1,
        paint,
      );
    }

    // AI Network Lines (subtle)
    final linePaint = Paint()
      ..color = const Color(0xFF00D1FF).withValues(alpha: 0.05)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    double lineY = (size.height * 1.5) - (progress * size.height * 2);
    if (lineY > 0 && lineY < size.height) {
      canvas.drawLine(
        Offset(0, lineY),
        Offset(size.width, lineY + 100),
        linePaint,
      );
      canvas.drawLine(
        Offset(0, lineY + 50),
        Offset(size.width, lineY - 50),
        linePaint,
      );
    }
  }

  void _drawBlob(
    Canvas canvas,
    Size size,
    Offset relativePos,
    double relativeRadius,
    Color color,
  ) {
    final center = Offset(
      size.width * relativePos.dx,
      size.height * relativePos.dy,
    );
    final radius = size.shortestSide * relativeRadius;

    // Animate blob slightly based on progress
    double animOffset = math.sin(progress * math.pi * 2) * 20;

    final paint = Paint()
      ..color = color
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 100);

    canvas.drawCircle(
      Offset(center.dx + animOffset, center.dy - animOffset),
      radius,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant BackgroundParticlesPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.isAccelerated != isAccelerated;
  }
}
