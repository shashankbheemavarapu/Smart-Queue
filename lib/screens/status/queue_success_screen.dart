import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/widgets/glass_card.dart';
import 'package:smart_queue/widgets/glowing_button.dart';
import 'package:smart_queue/screens/tracking/live_queue_tracking_screen.dart';

class QueueSuccessScreen extends StatelessWidget {
  const QueueSuccessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [context.colors.background, context.colors.iceBlue],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Success Animation / Icon
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      color: context.colors.success.withOpacity(0.1),
                      shape: BoxShape.circle,
                      border: Border.all(color: context.colors.success, width: 4),
                    ),
                    child: FaIcon(FontAwesomeIcons.check, size: 60, color: context.colors.success),
                  ),
                  SizedBox(height: 32),
                  
                  Text(
                    'Queue Joined Successfully!',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Your digital token has been generated.',
                    style: TextStyle(color: context.colors.textSecondary),
                  ),
                  SizedBox(height: 40),
                  
                  GlassCard(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        Text('YOUR TOKEN NUMBER', style: TextStyle(color: context.colors.textSecondary, letterSpacing: 1.5, fontSize: 12, fontWeight: FontWeight.bold)),
                        SizedBox(height: 8),
                        Text(
                          'A-43',
                          style: Theme.of(context).textTheme.displayLarge?.copyWith(
                                color: context.colors.primary,
                                fontSize: 64,
                              ),
                        ),
                        SizedBox(height: 24),
                        // QR Code Placeholder
                        Container(
                          width: 150,
                          height: 150,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: context.colors.primary.withOpacity(0.2)),
                          ),
                          child: Center(
                            child: FaIcon(FontAwesomeIcons.qrcode, size: 100, color: context.colors.textPrimary),
                          ),
                        ),
                        SizedBox(height: 24),
                        SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildInfoCol(context, 'Est. Wait', '45 min', FontAwesomeIcons.clock),
                            _buildInfoCol(context, 'Current', 'A-12', FontAwesomeIcons.users),
                          ],
                        ),
                        SizedBox(height: 24),
                        LinearProgressIndicator(
                          value: 0.3,
                          minHeight: 8,
                          backgroundColor: Colors.grey.withValues(alpha: 0.2),
                          valueColor: AlwaysStoppedAnimation<Color>(context.colors.primary),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        SizedBox(height: 8),
                        Text('31 people ahead of you', style: TextStyle(color: context.colors.textSecondary, fontSize: 12)),
                      ],
                    ),
                  ),
                  SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                      color: context.colors.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.colors.success.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FaIcon(FontAwesomeIcons.bolt, color: context.colors.success, size: 16),
                        SizedBox(width: 8),
                        Text(
                          'You saved 42 minutes today!',
                          style: TextStyle(color: context.colors.success, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  
                  const Spacer(),
                  GlowingButton(
                    text: 'Track Live Status',
                    icon: FontAwesomeIcons.locationCrosshairs,
                    onPressed: () {
                      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LiveQueueTrackingScreen()));
                    },
                  ),
                  SizedBox(height: 16),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context); // go back
                    },
                    child: Text('Back to Home', style: TextStyle(color: context.colors.textSecondary, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCol(BuildContext context, String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, color: context.colors.primary, size: 20),
        SizedBox(height: 8),
        Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: context.colors.textPrimary)),
        Text(label, style: TextStyle(color: context.colors.textSecondary, fontSize: 12)),
      ],
    );
  }
}
