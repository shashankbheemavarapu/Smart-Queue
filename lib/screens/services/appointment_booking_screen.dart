import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/models/place_details.dart';
import 'package:smart_queue/services/auth_service.dart';
import 'package:smart_queue/services/dynamic_booking_service.dart';
import 'package:smart_queue/screens/status/queue_confirmation_screen.dart';

class AppointmentBookingScreen extends StatefulWidget {
  final PlaceDetails place;
  const AppointmentBookingScreen({super.key, required this.place});

  @override
  State<AppointmentBookingScreen> createState() => _AppointmentBookingScreenState();
}

class _AppointmentBookingScreenState extends State<AppointmentBookingScreen> {
  final DynamicBookingService _bookingService = DynamicBookingService();
  final _formKey = GlobalKey<FormState>();

  String _patientName = '';
  String _phone = '';
  DateTime _selectedDate = DateTime.now();
  String _selectedTime = '09:00 AM';
  bool _isBooking = false;

  String? get currentUserId => AuthService().currentUserId;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(today) ? today : _selectedDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 60)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  final List<String> _timeSlots = [
    '09:00 AM', '10:00 AM', '11:00 AM', '12:00 PM',
    '02:00 PM', '03:00 PM', '04:00 PM', '05:00 PM'
  ];

  Future<void> _handleBooking() async {
    if (!_formKey.currentState!.validate()) return;
    final uid = currentUserId;
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to book an appointment.')),
      );
      return;
    }
    _formKey.currentState!.save();

    setState(() => _isBooking = true);

    try {
      final appointment = await _bookingService.bookAppointment(
        userId: uid,
        placeId: widget.place.placeId,
        placeName: widget.place.name,
        placeAddress: widget.place.address,
        category: widget.place.category,
        patientName: _patientName,
        phone: _phone,
        appointmentDate: _selectedDate,
        appointmentTime: _selectedTime,
      );

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => QueueConfirmationScreen(appointment: appointment)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBooking = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Booking failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Appointment Date', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: context.colors.textPrimary)),
        const SizedBox(height: 12),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: context.colors.cardBackground,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(
                children: [
                  Icon(Icons.calendar_today_outlined, color: context.colors.primary, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      DateFormat('EEE, MMM d, yyyy').format(_selectedDate),
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.colors.textPrimary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text('Change', style: TextStyle(color: context.colors.primary, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    final timeSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Appointment Time', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: context.colors.textPrimary)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: _timeSlots.map((time) {
            bool isSelected = _selectedTime == time;
            return ChoiceChip(
              label: Text(time),
              selected: isSelected,
              onSelected: (selected) {
                if (selected) setState(() => _selectedTime = time);
              },
              selectedColor: context.colors.primary,
              labelStyle: TextStyle(color: isSelected ? Colors.white : context.colors.textPrimary),
            );
          }).toList(),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        title: const Text('Book Appointment'),
        backgroundColor: context.colors.primary,
        foregroundColor: Colors.white,
      ),
      body: DesktopScrollbar(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: ResponsiveCenter(
            maxWidth: 560,
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Place Summary
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.colors.cardBackground,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.colors.primary.withValues(alpha: 0.15)),
                    ),
                    child: Row(
                      children: [
                        Icon(FontAwesomeIcons.hospital, color: context.colors.primary, size: 30),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.place.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: context.colors.textPrimary)),
                              const SizedBox(height: 4),
                              Text(widget.place.address, style: TextStyle(color: context.colors.textSecondary, fontSize: 12), maxLines: 2),
                            ],
                          ),
                        )
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Form Fields
                  Text('Patient Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: context.colors.textPrimary)),
                  const SizedBox(height: 16),
                  TextFormField(
                    textInputAction: TextInputAction.next,
                    style: TextStyle(color: context.colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Full Name',
                      prefixIcon: const Icon(Icons.person_outline),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                    onSaved: (val) => _patientName = val!,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) {
                      if (!_isBooking) _handleBooking();
                    },
                    style: TextStyle(color: context.colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Phone Number',
                      prefixIcon: const Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    keyboardType: TextInputType.phone,
                    validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                    onSaved: (val) => _phone = val!,
                  ),
                  const SizedBox(height: 32),

                  if (context.isDesktop)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: dateSection),
                        const SizedBox(width: 24),
                        Expanded(child: timeSection),
                      ],
                    )
                  else ...[
                    dateSection,
                    const SizedBox(height: 24),
                    timeSection,
                  ],
                  const SizedBox(height: 48),

                  // Submit Button
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isBooking ? null : _handleBooking,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: _isBooking
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text('Confirm Booking', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  )
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
