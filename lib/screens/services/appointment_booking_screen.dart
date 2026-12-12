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
  final String? serviceType;
  final List<String>? documentChecklist;

  const AppointmentBookingScreen({
    super.key,
    required this.place,
    this.serviceType,
    this.documentChecklist,
  });

  @override
  State<AppointmentBookingScreen> createState() =>
      _AppointmentBookingScreenState();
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
      final validSlots = _availableSlotsForDate(picked);
      setState(() {
        _selectedDate = picked;
        if (validSlots.isNotEmpty && !validSlots.contains(_selectedTime)) {
          _selectedTime = validSlots.first;
        }
      });
    }
  }

  final List<String> _timeSlots = [
    '09:00 AM',
    '10:00 AM',
    '11:00 AM',
    '12:00 PM',
    '02:00 PM',
    '03:00 PM',
    '04:00 PM',
    '05:00 PM',
  ];

  List<String> _availableSlotsForDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isToday =
        date.year == today.year &&
        date.month == today.month &&
        date.day == today.day;
    if (!isToday) return _timeSlots;

    final cutoff = now.add(const Duration(minutes: 30));
    return _timeSlots.where((slot) {
      final m = RegExp(
        r'^(\d{1,2}):(\d{2})\s*(AM|PM)$',
        caseSensitive: false,
      ).firstMatch(slot);
      if (m == null) return true;
      var hour = int.parse(m.group(1)!);
      final min = int.parse(m.group(2)!);
      final isPm = m.group(3)!.toUpperCase() == 'PM';
      if (isPm && hour != 12) hour += 12;
      if (!isPm && hour == 12) hour = 0;
      return DateTime(
        date.year,
        date.month,
        date.day,
        hour,
        min,
      ).isAfter(cutoff);
    }).toList();
  }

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
        serviceType: widget.serviceType,
      );

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => QueueConfirmationScreen(appointment: appointment),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBooking = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Booking failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Appointment Date',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: context.colors.textPrimary,
          ),
        ),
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
                  Icon(
                    Icons.calendar_today_outlined,
                    color: context.colors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      DateFormat('EEE, MMM d, yyyy').format(_selectedDate),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.colors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    'Change',
                    style: TextStyle(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    final availableSlots = _availableSlotsForDate(_selectedDate);
    final timeSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Appointment Time',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: context.colors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        if (availableSlots.isEmpty)
          Text(
            'No remaining slots today. Please pick tomorrow or a future date.',
            style: TextStyle(color: context.colors.error, fontSize: 13),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: availableSlots.map((time) {
              bool isSelected = _selectedTime == time;
              return ChoiceChip(
                label: Text(time),
                selected: isSelected,
                onSelected: (selected) {
                  if (selected) setState(() => _selectedTime = time);
                },
                selectedColor: context.colors.primary,
                labelStyle: TextStyle(
                  color: isSelected ? Colors.white : context.colors.textPrimary,
                ),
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
                      border: Border.all(
                        color: context.colors.primary.withValues(alpha: 0.15),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          widget.place.category.toLowerCase().contains(
                                    'govt',
                                  ) ||
                                  widget.place.category.toLowerCase().contains(
                                    'government',
                                  )
                              ? FontAwesomeIcons.landmark
                              : widget.place.category.toLowerCase().contains(
                                  'bus',
                                )
                              ? FontAwesomeIcons.bus
                              : FontAwesomeIcons.hospital,
                          color: context.colors.primary,
                          size: 30,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.place.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: context.colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.place.address,
                                style: TextStyle(
                                  color: context.colors.textSecondary,
                                  fontSize: 12,
                                ),
                                maxLines: 2,
                              ),
                              if (widget.serviceType != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Service: ${widget.serviceType}',
                                  style: TextStyle(
                                    color: context.colors.primary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.documentChecklist != null &&
                      widget.documentChecklist!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: context.colors.cardBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Required Documents Checklist',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: context.colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ...widget.documentChecklist!.map(
                            (d) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                '• $d',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.colors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),

                  // Form Fields
                  Text(
                    'Patient Details',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    textInputAction: TextInputAction.next,
                    style: TextStyle(color: context.colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Full Name',
                      prefixIcon: const Icon(Icons.person_outline),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (val) =>
                        val == null || val.isEmpty ? 'Required' : null,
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
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    keyboardType: TextInputType.phone,
                    validator: (val) =>
                        val == null || val.isEmpty ? 'Required' : null,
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
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: _isBooking
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              'Confirm Booking',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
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
