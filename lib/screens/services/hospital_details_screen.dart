import 'dart:math';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/services/appointment_service.dart';
import 'package:smart_queue/services/api_service.dart';
import 'package:smart_queue/screens/services/digital_smart_token_wallet_screen.dart';
import 'package:smart_queue/screens/tracking/live_queue_tracking_screen.dart';
import 'package:url_launcher/url_launcher.dart';

class HospitalDetailsScreen extends StatefulWidget {
  final NearbyPlace? place;
  const HospitalDetailsScreen({super.key, this.place});

  @override
  State<HospitalDetailsScreen> createState() => _HospitalDetailsScreenState();
}

class _HospitalDetailsScreenState extends State<HospitalDetailsScreen>
    with TickerProviderStateMixin {
  final AppointmentService _appointmentService = AppointmentService();
  late AnimationController _tokenAnimController;
  late Animation<double> _tokenPulse;

  // Queue state
  int _currentToken = 47;
  int _inQueue = 14;
  String _waitTime = '~22 min';
  final String _bestTime = '2–4 PM';
  bool _isJoining = false;
  bool _isBookmarked = false;

  // Booking state
  int _selectedDateIndex = 1; // Tue selected
  int _selectedTimeIndex = 2; // 11:00 AM selected
  String _selectedDepartment = 'General Medicine';
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _ageController = TextEditingController();

  // Doctor state
  List<Map<String, dynamic>> _doctors = [];
  bool _loadingDoctors = true;

  // Analytics — crowd level per hour (8 AM – 7 PM, values 0‑100)
  final List<int> _crowdData = [15, 40, 75, 90, 85, 70, 45, 55, 80, 65, 30, 20];
  final List<String> _hourLabels = ['8AM','9AM','10AM','11AM','12PM','1PM','2PM','3PM','4PM','5PM','6PM','7PM'];

  final List<String> _departments = [
    'General Medicine', 'Cardiology', 'Neurology', 'Orthopedic', 'Pediatrics',
  ];

  final List<String> _timeSlots = [
    '9:00 AM', '10:30 AM', '11:00 AM', '2:00 PM', '3:30 PM', '5:00 PM',
  ];

  // Date list — 20 days from today
  late List<DateTime> _dates;

  // Generate time slots for a given date
  List<String> _getSlotsForDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isToday = date.year == today.year &&
        date.month == today.month &&
        date.day == today.day;

    const allSlots = [
      '9:00 AM', '10:00 AM', '10:30 AM', '11:00 AM', '11:30 AM',
      '12:00 PM', '1:00 PM', '2:00 PM', '3:00 PM', '3:30 PM',
      '4:00 PM', '5:00 PM', '5:30 PM', '6:00 PM',
    ];

    if (!isToday) return allSlots;

    // For today, filter out past slots (add 30 min buffer)
    final cutoff = now.add(const Duration(minutes: 30));
    return allSlots.where((slot) {
      final parts = slot.split(RegExp(r'[:\s]'));
      int hour = int.parse(parts[0]);
      final min = int.parse(parts[1]);
      final isPm = parts[2].toUpperCase() == 'PM';
      if (isPm && hour != 12) hour += 12;
      if (!isPm && hour == 12) hour = 0;
      final slotTime = DateTime(date.year, date.month, date.day, hour, min);
      return slotTime.isAfter(cutoff);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _tokenAnimController = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));
    _tokenPulse = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _tokenAnimController, curve: Curves.easeInOut));
    _tokenAnimController.repeat(reverse: true);

    // Build 20-day date list starting from today
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _dates = List.generate(20, (i) => today.add(Duration(days: i)));
    _selectedDateIndex = 0; // today

    _loadDoctors();
    _loadQueue();
  }

  @override
  void dispose() {
    _tokenAnimController.dispose();
    super.dispose();
  }

  Future<void> _loadQueue() async {
    if (widget.place == null) return;
    try {
      final id = int.tryParse(widget.place!.placeId) ?? 1;
      final q = await ApiService.getDoctors(id); // reuse doctors call; queue via service
      // Use avgWaitMinutes from the place
    } catch (_) {}
    if (mounted) {
      setState(() {
        _waitTime = '~${widget.place?.avgWaitMinutes ?? 22} min';
      });
    }
  }

  Future<void> _loadDoctors() async {
    final id = int.tryParse(widget.place?.placeId ?? '') ?? 1;
    try {
      final raw = await ApiService.getDoctors(id);
      if (mounted) {
        setState(() {
          _doctors = raw
              .map<Map<String, dynamic>>((d) => {
                    'name': d['name'] ?? 'Dr. Unknown',
                    'spec': d['specialization'] ?? 'General',
                    'rating': 4.5,
                    'years': 8 + Random().nextInt(10),
                    'available': Random().nextBool(),
                    'nextTime': Random().nextBool() ? 'Now' : '2:30 PM',
                  })
              .toList();
          _loadingDoctors = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _doctors = [
            {'name': 'Dr. Priya Sharma', 'spec': 'Cardiologist', 'rating': 4.9, 'years': 12, 'available': true, 'nextTime': 'Now'},
            {'name': 'Dr. Arjun Mehta', 'spec': 'Neurologist', 'rating': 4.7, 'years': 8, 'available': false, 'nextTime': '2:30 PM'},
            {'name': 'Dr. Kavitha R.', 'spec': 'Orthopedic', 'rating': 4.8, 'years': 15, 'available': true, 'nextTime': 'Now'},
          ];
          _loadingDoctors = false;
        });
      }
    }
  }

  Future<void> _joinQueue() async {
    if (_nameController.text.trim().isEmpty ||
        _phoneController.text.trim().isEmpty ||
        _ageController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in your Patient Details (Name, Phone, and Age) first!'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }
    setState(() => _isJoining = true);
    try {
      final result = await _appointmentService.bookQueueToken(
          widget.place?.placeId ?? '1');
      final tokenNum = result['token_number'] ?? (_currentToken + 1);
      final waiting = result['waiting'] ?? _inQueue + 1;
      if (mounted) {
        setState(() {
          _inQueue = waiting;
          _currentToken = tokenNum;
        });
        _showQueueConfirmation(tokenNum, waiting);
      }
    } catch (_) {
      if (mounted) {
        _showQueueConfirmation(_currentToken + 1, _inQueue + 1);
      }
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  void _showQueueConfirmation(int tokenNum, int position) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 40, height: 4,
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(2)),
            ),
            // Checkmark circle
            Container(
              width: 72, height: 72,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1D7AFF), Color(0xFF00D1FF)],
                  begin: Alignment.topLeft, end: Alignment.bottomRight),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_rounded, color: Colors.white, size: 36),
            ),
            const SizedBox(height: 16),
            const Text('You\'re in the Queue!',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
            const SizedBox(height: 6),
            const Text('Your token has been generated successfully',
              style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8))),
            const SizedBox(height: 24),
            // Token info card
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F6FF),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFDDE9FF)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _queueStat('Your Token',
                    'A-${tokenNum.toString().padLeft(3, '0')}',
                    const Color(0xFF0A84FF)),
                  Container(width: 1, height: 40, color: const Color(0xFFE2E8F0)),
                  _queueStat('Wait Time', _waitTime, const Color(0xFFF59E0B)),
                  Container(width: 1, height: 40, color: const Color(0xFFE2E8F0)),
                  _queueStat('Position', '#$position', const Color(0xFF0A84FF)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Info banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F6FF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Color(0xFF0A84FF), size: 18),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'You\'ll receive a notification 5 minutes before your turn. Please arrive at the hospital 10 minutes early.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF475569), height: 1.5)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Track My Queue button
            SizedBox(
              width: double.infinity, height: 54,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const DigitalSmartTokenWalletScreen()));
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0A84FF),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  elevation: 0,
                ),
                child: const Text('Track My Queue',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _queueStat(String label, String value, Color valueColor) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
        const SizedBox(height: 6),
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: valueColor)),
      ],
    );
  }

  Future<void> _bookAppointment() async {
    if (widget.place == null) return;
    final selectedDate = _dates[_selectedDateIndex];
    final selectedTime = _timeSlots[_selectedTimeIndex];
    setState(() => _isJoining = true);
    try {
      final id = int.tryParse(widget.place!.placeId) ?? 1;
      final doctors = await ApiService.getDoctors(id);
      final doctorId = doctors.isNotEmpty ? (doctors.first['id'] as int) : 1;
      await _appointmentService.bookAppointment(
        placeId: widget.place!.placeId,
        placeName: widget.place!.name,
        placeAddress: widget.place!.address,
        appointmentDate: selectedDate,
        appointmentTime: selectedTime,
        patientName: 'Guest',
        phone: '0000000000',
        doctorId: doctorId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Appointment booked for $selectedTime on ${_dayLabel(selectedDate)} ${selectedDate.day}!'),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Appointment booked! (offline mode)')),
        );
      }
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  String _dayLabel(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[d.weekday - 1];
  }

  Color _crowdColor(int value) {
    if (value < 40) return const Color(0xFF10B981); // green - low
    if (value < 70) return const Color(0xFFF59E0B); // orange - moderate
    return const Color(0xFFEF4444); // red - peak
  }

  int get _currentHourIndex {
    final h = DateTime.now().hour;
    if (h < 8) return 0;
    if (h > 19) return _crowdData.length - 1;
    return h - 8;
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.place?.name ?? 'Apollo Hospitals Chennai';
    final address = widget.place?.address ?? 'Chennai, Tamil Nadu';
    final rating = widget.place?.rating ?? 4.8;
    final isOpen = widget.place?.openNow ?? true;

    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              _buildAppBar(title, address, isOpen, rating),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildChips(),
                    const SizedBox(height: 16),
                    _buildLiveTokenCard(),
                    const SizedBox(height: 16),
                    _buildWaitTimeAnalytics(),
                    const SizedBox(height: 20),
                    _buildDoctorAvailability(),
                    const SizedBox(height: 20),
                    _buildBookAppointment(),
                    const SizedBox(height: 16),
                    _buildEmergencyBanner(),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ],
          ),
          // Bottom bar
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: _buildBottomBar(),
          ),
        ],
      ),
    );
  }

  // ── App Bar ────────────────────────────────────────────────────────────────
  Widget _buildAppBar(String title, String address, bool isOpen, double rating) {
    return SliverAppBar(
      expandedHeight: 230,
      floating: false,
      pinned: true,
      backgroundColor: Colors.white,
      elevation: 0,
      leading: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8)],
          ),
          child: const Icon(Icons.arrow_back, color: Color(0xFF1E293B), size: 20),
        ),
      ),
      actions: [
        GestureDetector(
          onTap: () => setState(() => _isBookmarked = !_isBookmarked),
          child: Container(
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8)],
            ),
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Icon(
                _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                color: _isBookmarked ? const Color(0xFF0A84FF) : const Color(0xFF1E293B),
                size: 20,
              ),
            ),
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFDDE9FF), Color(0xFFF0F4FF)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 90, height: 90,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 20)],
                      ),
                      child: Icon(FontAwesomeIcons.hospital, color: const Color(0xFF0A84FF), size: 36),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _statusBadge(isOpen),
                        const SizedBox(width: 8),
                        _ratingBadge(rating),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        widget.place?.name ?? 'Apollo Hospitals Chennai',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusBadge(bool isOpen) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 7, height: 7,
            decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(isOpen ? 'Open' : 'Closed',
            style: TextStyle(
              color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444),
              fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _ratingBadge(double rating) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star, color: Color(0xFFF59E0B), size: 13),
          const SizedBox(width: 3),
          Text(rating.toStringAsFixed(1),
            style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  // ── Chips ─────────────────────────────────────────────────────────────────
  Widget _buildChips() {
    final chips = [
      {'icon': Icons.local_hospital, 'label': 'Multi-Specialty', 'color': const Color(0xFF0A84FF)},
      {'icon': Icons.bed, 'label': '450 Beds', 'color': const Color(0xFF10B981)},
      {'icon': Icons.emergency, 'label': '24/7 ER', 'color': const Color(0xFFEF4444)},
      {'icon': Icons.directions_car, 'label': 'Parking', 'color': const Color(0xFFF59E0B)},
    ];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: chips.length,
        separatorBuilder: (_, index) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final c = chips[i];
          final color = c['color'] as Color;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(c['icon'] as IconData, color: color, size: 13),
                const SizedBox(width: 5),
                Text(c['label'] as String,
                  style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Live Token Card ────────────────────────────────────────────────────────
  Widget _buildLiveTokenCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF1D7AFF), Color(0xFF0A84FF), Color(0xFF00D1FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0A84FF).withValues(alpha: 0.35),
              blurRadius: 20, offset: const Offset(0, 8)),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left: token number
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8, height: 8,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.6), blurRadius: 6)],
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('LIVE TOKEN',
                        style: TextStyle(color: Colors.white70, fontSize: 11,
                          fontWeight: FontWeight.w600, letterSpacing: 1.2)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ScaleTransition(
                    scale: _tokenPulse,
                    child: Text(
                      'A-0${_currentToken.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        color: Colors.white, fontSize: 42,
                        fontWeight: FontWeight.bold, letterSpacing: -1),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text('Currently serving',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                ],
              ),
            ),
            // Divider
            Container(width: 1, height: 90, color: Colors.white.withValues(alpha: 0.3)),
            const SizedBox(width: 16),
            // Right: stats
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _tokenStat(Icons.access_time, 'Wait Time', _waitTime),
                const SizedBox(height: 12),
                _tokenStat(Icons.people, 'In Queue', '$_inQueue people'),
                const SizedBox(height: 12),
                _tokenStat(Icons.schedule, 'Best Time', _bestTime),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tokenStat(IconData icon, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: Colors.white70, size: 12),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
          ],
        ),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
      ],
    );
  }

  // ── Wait Time Analytics ────────────────────────────────────────────────────
  Widget _buildWaitTimeAnalytics() {
    final currentHour = _currentHourIndex;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A84FF).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.bar_chart, color: Color(0xFF0A84FF), size: 18),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('Wait Time Analytics',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                    Text('Crowd level by hour today',
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                  ],
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    _crowdData[currentHour] < 40 ? 'Now: Low'
                        : _crowdData[currentHour] < 70 ? 'Now: Moderate' : 'Now: Peak',
                    style: TextStyle(
                      color: _crowdColor(_crowdData[currentHour]),
                      fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Bar chart
            SizedBox(
              height: 100,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(_crowdData.length, (i) {
                  final isCurrent = i == currentHour;
                  final val = _crowdData[i];
                  final barH = (val / 100) * 80;
                  return Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (isCurrent)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A84FF),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text('${val}m',
                              style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
                          ),
                        const SizedBox(height: 2),
                        AnimatedContainer(
                          duration: Duration(milliseconds: 400 + i * 50),
                          curve: Curves.easeOut,
                          height: barH,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: isCurrent ? const Color(0xFF0A84FF) : _crowdColor(val),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(_hourLabels[i],
                          style: TextStyle(
                            fontSize: 8.5,
                            color: isCurrent ? const Color(0xFF0A84FF) : const Color(0xFF94A3B8),
                            fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal)),
                      ],
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 12),
            // Legend
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _legendItem(const Color(0xFF10B981), 'Low'),
                const SizedBox(width: 16),
                _legendItem(const Color(0xFFF59E0B), 'Moderate'),
                const SizedBox(width: 16),
                _legendItem(const Color(0xFFEF4444), 'Peak'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
      ],
    );
  }

  // ── Doctor Availability ────────────────────────────────────────────────────
  Widget _buildDoctorAvailability() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Doctor Availability',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
              Text(
                _loadingDoctors ? '...' : '${_doctors.length} available',
                style: const TextStyle(color: Color(0xFF0A84FF), fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_loadingDoctors)
          const Center(child: CircularProgressIndicator())
        else
          SizedBox(
            height: 160,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _doctors.length,
              separatorBuilder: (_, index) => const SizedBox(width: 12),
              itemBuilder: (_, i) => _buildDoctorCard(_doctors[i]),
            ),
          ),
      ],
    );
  }

  Widget _buildDoctorCard(Map<String, dynamic> d) {
    final isAvailable = d['available'] as bool;
    return Container(
      width: 130,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isAvailable
              ? const Color(0xFF10B981).withValues(alpha: 0.3)
              : Colors.grey.withValues(alpha: 0.15)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Container(
                width: 48, height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF6FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(FontAwesomeIcons.userDoctor, color: Color(0xFF0A84FF), size: 22),
              ),
              Positioned(
                right: 0, bottom: 0,
                child: Container(
                  width: 12, height: 12,
                  decoration: BoxDecoration(
                    color: isAvailable ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(d['name'],
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
            maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(d['spec'],
            style: const TextStyle(fontSize: 10, color: Color(0xFF0A84FF))),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.star, color: Color(0xFFF59E0B), size: 11),
              const SizedBox(width: 2),
              Text('${d['rating']}', style: const TextStyle(fontSize: 10, color: Color(0xFF64748B))),
              const SizedBox(width: 4),
              Text('${d['years']} yrs', style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isAvailable
                  ? const Color(0xFF10B981).withValues(alpha: 0.1)
                  : const Color(0xFFF59E0B).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isAvailable ? Icons.circle : Icons.access_time,
                  color: isAvailable ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                  size: 9),
                const SizedBox(width: 3),
                Text(
                  isAvailable ? 'Now' : d['nextTime'],
                  style: TextStyle(
                    color: isAvailable ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                    fontSize: 10, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Book Appointment ───────────────────────────────────────────────────────
  Widget _buildBookAppointment() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF7C3AED), Color(0xFF9F5FE8)],
                      begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.calendar_month, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 12),
                const Text('Book Appointment',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
              ],
            ),
            const SizedBox(height: 18),

            // Select Date — horizontal 20-day scroll
            const Text('Select Date',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
            const SizedBox(height: 10),
            SizedBox(
              height: 72,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _dates.length,
                separatorBuilder: (_, index) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final d = _dates[i];
                  final isSelected = i == _selectedDateIndex;
                  final isToday = i == 0;
                  return GestureDetector(
                    onTap: () => setState(() {
                      _selectedDateIndex = i;
                      _selectedTimeIndex = 0;
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 54,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF0A84FF) : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? Colors.transparent
                              : isToday
                                  ? const Color(0xFF0A84FF).withValues(alpha: 0.4)
                                  : const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            isToday && !isSelected ? 'Today' : _dayLabel(d),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: isSelected
                                  ? Colors.white70
                                  : isToday
                                      ? const Color(0xFF0A84FF)
                                      : const Color(0xFF94A3B8))),
                          const SizedBox(height: 4),
                          Text('${d.day}',
                            style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold,
                              color: isSelected
                                  ? Colors.white
                                  : isToday
                                      ? const Color(0xFF0A84FF)
                                      : const Color(0xFF1E293B))),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 18),

            // Select Time — filtered by date
            const Text('Select Time',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
            const SizedBox(height: 10),
            Builder(builder: (ctx) {
              final slots = _getSlotsForDate(_dates[_selectedDateIndex]);
              if (slots.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, color: Color(0xFFF59E0B), size: 16),
                      SizedBox(width: 8),
                      Text('No slots available for today. Please select another date.',
                        style: TextStyle(fontSize: 12, color: Color(0xFFF59E0B))),
                    ],
                  ),
                );
              }
              if (_selectedTimeIndex >= slots.length) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _selectedTimeIndex = 0);
                });
              }
              return Wrap(
                spacing: 8, runSpacing: 8,
                children: List.generate(slots.length, (i) {
                  final isSelected = i == _selectedTimeIndex;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedTimeIndex = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF0A84FF) : Colors.transparent,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: isSelected ? Colors.transparent : const Color(0xFFE2E8F0)),
                      ),
                      child: Text(slots[i],
                        style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w500,
                          color: isSelected ? Colors.white : const Color(0xFF1E293B))),
                    ),
                  );
                }),
              );
            }),
            const SizedBox(height: 18),

            // Department dropdown
            const Text('Department',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedDepartment,
                  isExpanded: true,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF0A84FF)),
                  style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                  dropdownColor: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  items: _departments.map((dept) => DropdownMenuItem(
                    value: dept,
                    child: Text(dept),
                  )).toList(),
                  onChanged: (val) => setState(() => _selectedDepartment = val!),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Patient Details
            const Text('Patient Details',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  // Full Name
                  TextField(
                    controller: _nameController,
                    style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
                    decoration: InputDecoration(
                      hintText: 'Full Name',
                      hintStyle: const TextStyle(color: Color(0xFFCBD5E1)),
                      labelText: 'Full Name',
                      labelStyle: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.person_outline, color: Color(0xFF0A84FF), size: 20),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  // Phone Number
                  TextField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
                    decoration: InputDecoration(
                      hintText: '+91 00000 00000',
                      hintStyle: const TextStyle(color: Color(0xFFCBD5E1)),
                      labelText: 'Phone Number',
                      labelStyle: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.phone_outlined, color: Color(0xFF0A84FF), size: 20),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  // Age
                  TextField(
                    controller: _ageController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
                    decoration: InputDecoration(
                      hintText: 'Age',
                      hintStyle: const TextStyle(color: Color(0xFFCBD5E1)),
                      labelText: 'Age',
                      labelStyle: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.calendar_today_outlined, color: Color(0xFF0A84FF), size: 20),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Emergency Banner ───────────────────────────────────────────────────────
  Widget _buildEmergencyBanner() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFEEEE),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.emergency, color: Color(0xFFEF4444), size: 22),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Emergency Support',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFFEF4444))),
                  Text('24/7 emergency care available',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                ],
              ),
            ),
            Row(
              children: [
                GestureDetector(
                  onTap: () async {
                    final placeId = int.tryParse(widget.place?.osmId ?? '1') ?? 1;
                    final res = await ApiService.bookHospitalToken(
                      placeId,
                      isEmergency: true,
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Emergency Priority Pass Activated!'),
                        backgroundColor: Colors.red,
                      ),
                    );
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => LiveQueueTrackingScreen(
                          hospitalId: placeId,
                          tokenCode: res?['token_code'] ?? 'EMERGENCY-E1',
                          isEmergency: true,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.flash_on, color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text('Emergency Pass',
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => launchUrl(Uri.parse('tel:108')),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFEF4444)),
                    ),
                    child: const Text('Call 108',
                      style: TextStyle(color: Color(0xFFEF4444), fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Bottom Bar ─────────────────────────────────────────────────────────────
  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, -4))],
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Current Token',
                style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
              Text('A-0${_currentToken.toString().padLeft(2, '0')} • $_waitTime',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
            ],
          ),
          const Spacer(),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _isJoining ? null : _joinQueue,
              icon: _isJoining
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.add_circle_outline, size: 18),
              label: const Text('Join Queue', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0A84FF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
