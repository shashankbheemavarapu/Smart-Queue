import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/models/place_details.dart';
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
  final DateTime _selectedDate = DateTime.now();
  String _selectedTime = '09:00 AM';
  bool _isBooking = false;

  final List<String> _timeSlots = [
    '09:00 AM', '10:00 AM', '11:00 AM', '12:00 PM',
    '02:00 PM', '03:00 PM', '04:00 PM', '05:00 PM'
  ];

  Future<void> _handleBooking() async {
    if (!_formKey.currentState!.validate()) return;
    _formKey.currentState!.save();

    setState(() => _isBooking = true);

    try {
      final appointment = await _bookingService.bookAppointment(
        userId: 'currentUser123', // Mock user for now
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
      setState(() => _isBooking = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Booking failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Book Appointment'),
        backgroundColor: context.colors.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Place Summary
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.colors.primary.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: context.colors.primary.withValues(alpha: 0.1)),
                ),
                child: Row(
                  children: [
                    Icon(FontAwesomeIcons.hospital, color: context.colors.primary, size: 30),
                    SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.place.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          SizedBox(height: 4),
                          Text(widget.place.address, style: TextStyle(color: Colors.grey[700], fontSize: 12), maxLines: 2),
                        ],
                      ),
                    )
                  ],
                ),
              ),
              SizedBox(height: 32),

              // Form Fields
              Text('Patient Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              SizedBox(height: 16),
              TextFormField(
                decoration: InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                onSaved: (val) => _patientName = val!,
              ),
              SizedBox(height: 16),
              TextFormField(
                decoration: InputDecoration(
                  labelText: 'Phone Number',
                  prefixIcon: Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                keyboardType: TextInputType.phone,
                validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                onSaved: (val) => _phone = val!,
              ),
              SizedBox(height: 32),

              // Date & Time
              Text('Appointment Time', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              SizedBox(height: 16),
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
                    labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.black87),
                  );
                }).toList(),
              ),
              SizedBox(height: 48),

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
                      ? CircularProgressIndicator(color: Colors.white)
                      : Text('Confirm Booking', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}
