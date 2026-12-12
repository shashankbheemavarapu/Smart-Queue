import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/models/appointment_model.dart';
import 'package:smart_queue/screens/dashboard/home_dashboard.dart';

class QueueConfirmationScreen extends StatelessWidget {
  final AppointmentModel appointment;
  const QueueConfirmationScreen({super.key, required this.appointment});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.primary,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(height: 40),
            Icon(FontAwesomeIcons.circleCheck, color: Colors.white, size: 60),
            SizedBox(height: 16),
            Text(
              'Booking Confirmed!',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 40),

            // Ticket Card
            Expanded(
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  children: [
                    Text(
                      'Your Token Number',
                      style: TextStyle(color: Colors.grey[600], fontSize: 16),
                    ),
                    SizedBox(height: 8),
                    Text(
                      appointment.tokenNumber,
                      style: TextStyle(
                        color: context.colors.primary,
                        fontSize: 48,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                      ),
                    ),
                    const Divider(height: 40),

                    _buildRow('Place', appointment.placeName),
                    SizedBox(height: 16),
                    _buildRow('Patient', appointment.patientName),
                    SizedBox(height: 16),
                    _buildRow('Time', appointment.appointmentTime),

                    const Spacer(),

                    // QR Code
                    Center(
                      child: QrImageView(
                        data: appointment.appointmentId,
                        version: QrVersions.auto,
                        size: 150.0,
                        foregroundColor: context.colors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Scan at the reception',
                      style: TextStyle(color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const HomeDashboard()),
                      (route) => false,
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.white, width: 2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    'Back to Home',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 80,
          child: Text(label, style: TextStyle(color: Colors.grey)),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
      ],
    );
  }
}
