import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/models/queue_token_model.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/services/appointment_service.dart';
import 'package:smart_queue/services/api_service.dart';
import 'package:smart_queue/screens/services/digital_smart_token_wallet_screen.dart';
import 'package:smart_queue/screens/tracking/live_queue_tracking_screen.dart';
import 'package:smart_queue/theme/app_colors.dart';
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
  final QueueRepository _queueRepo = QueueRepository();
  late AnimationController _tokenAnimController;
  late Animation<double> _tokenPulse;
  StreamSubscription<QueueDocumentModel?>? _queueSub;

  // Queue state (populated strictly from Firestore)
  int? _currentToken;
  int? _inQueue;
  String? _nowServingCode;
  String _waitTime = 'Unavailable';
  bool _queueUnavailable = false;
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
  final List<String> _hourLabels = [
    '8AM',
    '9AM',
    '10AM',
    '11AM',
    '12PM',
    '1PM',
    '2PM',
    '3PM',
    '4PM',
    '5PM',
    '6PM',
    '7PM',
  ];

  final List<String> _departments = [
    'General Medicine',
    'Cardiology',
    'Neurology',
    'Orthopedic',
    'Pediatrics',
  ];

  final List<String> _timeSlots = [
    '9:00 AM',
    '10:30 AM',
    '11:00 AM',
    '2:00 PM',
    '3:30 PM',
    '5:00 PM',
  ];

  // Date list — 20 days from today
  late List<DateTime> _dates;

  // Generate time slots for a given date
  List<String> _getSlotsForDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isToday =
        date.year == today.year &&
        date.month == today.month &&
        date.day == today.day;

    const allSlots = [
      '9:00 AM',
      '10:00 AM',
      '10:30 AM',
      '11:00 AM',
      '11:30 AM',
      '12:00 PM',
      '1:00 PM',
      '2:00 PM',
      '3:00 PM',
      '3:30 PM',
      '4:00 PM',
      '5:00 PM',
      '5:30 PM',
      '6:00 PM',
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
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _tokenPulse = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _tokenAnimController, curve: Curves.easeInOut),
    );
    _tokenAnimController.repeat(reverse: true);

    // Build 20-day date list starting from today
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _dates = List.generate(20, (i) => today.add(Duration(days: i)));
    _selectedDateIndex = 0; // today

    _loadDoctors();
    _loadQueue();
    _loadBookmarkState();
  }

  @override
  void dispose() {
    _queueSub?.cancel();
    _tokenAnimController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  Future<void> _loadBookmarkState() async {
    final place = widget.place;
    if (place == null || Firebase.apps.isEmpty) return;
    try {
      final saved = await ApiService.getSavedServices();
      if (!mounted) return;
      final isSaved = saved.any((item) => item['placeId'] == place.placeId);
      setState(() => _isBookmarked = isSaved);
    } catch (_) {}
  }

  Future<void> _toggleBookmark() async {
    final place = widget.place;
    if (place == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bookmark unavailable for this preview.')),
      );
      return;
    }
    final nextVal = !_isBookmarked;
    setState(() => _isBookmarked = nextVal);
    try {
      await ApiService.toggleSavedPlace(place, save: nextVal);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextVal ? 'Saved to bookmarks.' : 'Removed from bookmarks.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBookmarked = !nextVal);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update bookmark: $e'),
          backgroundColor: context.colors.error,
        ),
      );
    }
  }

  Future<void> _loadQueue() async {
    if (widget.place == null || Firebase.apps.isEmpty) {
      setState(() {
        _queueUnavailable = true;
        _currentToken = null;
        _inQueue = null;
        _nowServingCode = null;
        _waitTime = 'Unavailable';
      });
      return;
    }
    _queueSub?.cancel();
    _queueSub = _queueRepo
        .watchQueue(widget.place!.placeId)
        .listen(
          (queue) {
            if (!mounted) return;
            if (queue == null) {
              setState(() {
                _queueUnavailable = true;
                _currentToken = null;
                _inQueue = null;
                _nowServingCode = null;
                _waitTime = 'Unavailable';
              });
              return;
            }
            setState(() {
              _queueUnavailable = false;
              _currentToken = queue.nowServingNumber;
              _inQueue = queue.waitingCount;
              _nowServingCode = queue.nowServingToken;
              _waitTime = '~${queue.estimatedWaitingMinutes} min';
            });
          },
          onError: (_) {
            if (!mounted) return;
            setState(() {
              _queueUnavailable = true;
              _waitTime = 'Unavailable';
            });
          },
        );
  }

  Future<void> _loadDoctors() async {
    final placeId = widget.place?.placeId ?? '1';
    try {
      final raw = await ApiService.getDoctors(placeId);
      if (mounted) {
        setState(() {
          _doctors = raw
              .map<Map<String, dynamic>>(
                (d) => {
                  'id': (d['id'] as num?)?.toInt() ?? 1,
                  'name': d['name'] ?? 'Dr. Unknown',
                  'spec': d['specialization'] ?? 'General',
                  'rating': (d['rating'] as num?)?.toDouble() ?? 4.7,
                  'years': (d['years'] as num?)?.toInt() ?? 10,
                  'available': d['available'] as bool? ?? true,
                  'nextTime': d['nextTime']?.toString() ?? 'Now',
                },
              )
              .toList();
          _loadingDoctors = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _doctors = [];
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
          content: Text(
            'Please fill in your Patient Details (Name, Phone, and Age) first!',
          ),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }
    setState(() => _isJoining = true);
    try {
      final result = await _appointmentService.bookQueueToken(
        widget.place?.placeId ?? '1',
        placeName: widget.place?.name,
        category: widget.place?.category ?? 'Hospital',
        queueType: _selectedDepartment,
        patientName: _nameController.text.trim(),
      );
      final tokenNum =
          (result['token_number'] as num?)?.toInt() ??
          ((_currentToken ?? 0) + 1);
      final tokenCode = result['token_code']?.toString();
      final waiting =
          (result['waiting'] as num?)?.toInt() ?? ((_inQueue ?? 0) + 1);
      if (mounted) {
        setState(() {
          _queueUnavailable = false;
          _inQueue = waiting;
          _currentToken = tokenNum;
        });
        _showQueueConfirmation(tokenNum, waiting, tokenCode: tokenCode);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to join queue: $e'),
            backgroundColor: context.colors.error,
          ),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  void _showQueueConfirmation(int tokenNum, int position, {String? tokenCode}) {
    final formattedToken =
        tokenCode ?? 'H-${tokenNum.toString().padLeft(3, '0')}';
    showAdaptiveSheet(
      context: context,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: context.colors.cardBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: Theme.of(context).dividerColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Checkmark circle
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1D7AFF), Color(0xFF00D1FF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Colors.white,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'You\'re in the Queue!',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: context.colors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Your token has been generated successfully',
              style: TextStyle(
                fontSize: 13,
                color: context.colors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            // Token info card
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
              decoration: BoxDecoration(
                color: context.colors.iceBlue,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: context.colors.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _queueStat(
                    'Your Token',
                    formattedToken,
                    const Color(0xFF0A84FF),
                  ),
                  Container(
                    width: 1,
                    height: 40,
                    color: Theme.of(context).dividerColor,
                  ),
                  _queueStat('Wait Time', _waitTime, const Color(0xFFF59E0B)),
                  Container(
                    width: 1,
                    height: 40,
                    color: Theme.of(context).dividerColor,
                  ),
                  _queueStat('Position', '#$position', const Color(0xFF0A84FF)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Info banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.colors.iceBlue,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: context.colors.primary,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'You\'ll receive a notification 5 minutes before your turn. Please arrive at the hospital 10 minutes early.',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Track My Queue button
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const DigitalSmartTokenWalletScreen(),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0A84FF),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Track My Queue',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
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
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Future<void> _bookAppointment() async {
    if (widget.place == null) return;
    final patientName = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    if (patientName.isEmpty || phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Please enter your Full Name and Phone Number first.',
          ),
          backgroundColor: context.colors.error,
        ),
      );
      return;
    }
    final selectedDate = _dates[_selectedDateIndex];
    final slots = _getSlotsForDate(selectedDate);
    final selectedTime = slots.isNotEmpty
        ? slots[_selectedTimeIndex.clamp(0, slots.length - 1)]
        : _timeSlots[_selectedTimeIndex.clamp(0, _timeSlots.length - 1)];
    setState(() => _isJoining = true);
    try {
      final placeId = widget.place!.placeId;
      final doctors = await ApiService.getDoctors(placeId);
      final doctorId = doctors.isNotEmpty
          ? (doctors.first['id'] as int? ?? 1)
          : 1;
      await _appointmentService.bookAppointment(
        placeId: placeId,
        placeName: widget.place!.name,
        placeAddress: widget.place!.address,
        appointmentDate: selectedDate,
        appointmentTime: selectedTime,
        patientName: patientName,
        phone: phone,
        doctorId: doctorId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Appointment booked for $selectedTime on ${_dayLabel(selectedDate)} ${selectedDate.day}!',
            ),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to book appointment: $e'),
            backgroundColor: context.colors.error,
          ),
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
    final title = widget.place?.name ?? 'Hospital Details';
    final address = widget.place?.address ?? 'Address unavailable';
    final rating = widget.place?.rating ?? 0.0;
    final isOpen = widget.place?.openNow ?? true;

    if (context.isDesktop) {
      return Scaffold(
        backgroundColor: context.colors.background,
        appBar: AppBar(
          backgroundColor: context.colors.cardBackground,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: context.colors.textPrimary),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            title,
            style: TextStyle(
              color: context.colors.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          actions: [
            IconButton(
              icon: Icon(
                _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                color: _isBookmarked
                    ? context.colors.primary
                    : context.colors.textPrimary,
              ),
              onPressed: _toggleBookmark,
            ),
          ],
        ),
        body: ResponsiveCenter(
          maxWidth: 1200,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 6,
                  child: DesktopScrollbar(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(right: 12, bottom: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 360),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: _buildDesktopHeroHeader(
                                title,
                                address,
                                isOpen,
                                rating,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildChips(),
                          const SizedBox(height: 16),
                          _buildLiveTokenCard(),
                          const SizedBox(height: 16),
                          _buildWaitTimeAnalytics(),
                          const SizedBox(height: 20),
                          _buildDoctorAvailability(),
                          const SizedBox(height: 20),
                          _buildEmergencyBanner(),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 4,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        _buildBookAppointment(),
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: _buildBottomBar(),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.background,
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
          Positioned(left: 0, right: 0, bottom: 0, child: _buildBottomBar()),
        ],
      ),
    );
  }

  Widget _buildDesktopHeroHeader(
    String title,
    String address,
    bool isOpen,
    double rating,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [context.colors.iceBlue, context.colors.cardBackground],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: context.colors.cardBackground,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 20,
                ),
              ],
            ),
            child: Icon(
              FontAwesomeIcons.hospital,
              color: context.colors.primary,
              size: 34,
            ),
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
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: context.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            address,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: context.colors.textSecondary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ── App Bar ────────────────────────────────────────────────────────────────
  Widget _buildAppBar(
    String title,
    String address,
    bool isOpen,
    double rating,
  ) {
    return SliverAppBar(
      expandedHeight: 260,
      floating: false,
      pinned: true,
      backgroundColor: context.colors.cardBackground,
      elevation: 0,
      leading: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: context.colors.cardBackground,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 8,
              ),
            ],
          ),
          child: Icon(
            Icons.arrow_back,
            color: context.colors.textPrimary,
            size: 20,
          ),
        ),
      ),
      actions: [
        GestureDetector(
          onTap: _toggleBookmark,
          child: Container(
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: context.colors.cardBackground,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Icon(
                _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                color: _isBookmarked
                    ? context.colors.primary
                    : context.colors.textPrimary,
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
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [context.colors.iceBlue, context.colors.background],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 90,
                      height: 90,
                      decoration: BoxDecoration(
                        color: context.colors.cardBackground,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 20,
                          ),
                        ],
                      ),
                      child: Icon(
                        FontAwesomeIcons.hospital,
                        color: context.colors.primary,
                        size: 36,
                      ),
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
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: context.colors.textPrimary,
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
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
              color: Color(0xFF10B981),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            isOpen ? 'Open' : 'Closed',
            style: TextStyle(
              color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _ratingBadge(double rating) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star, color: Color(0xFFF59E0B), size: 13),
          const SizedBox(width: 3),
          Text(
            rating > 0 ? rating.toStringAsFixed(1) : 'OSM',
            style: const TextStyle(
              color: Color(0xFFF59E0B),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ── Chips ─────────────────────────────────────────────────────────────────
  Widget _buildChips() {
    final chips = [
      {
        'icon': Icons.local_hospital,
        'label': 'Multi-Specialty',
        'color': const Color(0xFF0A84FF),
      },
      {
        'icon': Icons.bed,
        'label': '450 Beds',
        'color': const Color(0xFF10B981),
      },
      {
        'icon': Icons.emergency,
        'label': '24/7 ER',
        'color': const Color(0xFFEF4444),
      },
      {
        'icon': Icons.directions_car,
        'label': 'Parking',
        'color': const Color(0xFFF59E0B),
      },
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
                Text(
                  c['label'] as String,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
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
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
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
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.white.withValues(alpha: 0.6),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _queueUnavailable ? 'QUEUE STATUS' : 'LIVE TOKEN',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ScaleTransition(
                    scale: _tokenPulse,
                    child: Text(
                      _nowServingCode ??
                          (_currentToken != null
                              ? 'H-${_currentToken.toString().padLeft(3, '0')}'
                              : '--'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 42,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _queueUnavailable
                        ? 'No live queue yet (joins start at #1)'
                        : 'Currently serving',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
            // Divider
            Container(
              width: 1,
              height: 90,
              color: Colors.white.withValues(alpha: 0.3),
            ),
            const SizedBox(width: 16),
            // Right: stats
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _tokenStat(Icons.access_time, 'Wait Time', _waitTime),
                const SizedBox(height: 12),
                _tokenStat(
                  Icons.people,
                  'In Queue',
                  _inQueue != null ? '$_inQueue people' : 'Unavailable',
                ),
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
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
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
          color: context.colors.cardBackground,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
            ),
          ],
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
                  child: const Icon(
                    Icons.bar_chart,
                    color: Color(0xFF0A84FF),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Typical Visiting Pattern (Heuristic)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: context.colors.textPrimary,
                        ),
                      ),
                      Text(
                        'Reference hourly estimate (live wait shown above)',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _crowdData[currentHour] < 40
                        ? 'Now: Low'
                        : _crowdData[currentHour] < 70
                        ? 'Now: Moderate'
                        : 'Now: Peak',
                    style: TextStyle(
                      color: _crowdColor(_crowdData[currentHour]),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Bar chart
            SizedBox(
              height: 148,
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A84FF),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${val}m',
                                maxLines: 1,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 2),
                        AnimatedContainer(
                          duration: Duration(milliseconds: 400 + i * 50),
                          curve: Curves.easeOut,
                          height: barH,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: isCurrent
                                ? const Color(0xFF0A84FF)
                                : _crowdColor(val),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _hourLabels[i],
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 8.5,
                              color: isCurrent
                                  ? const Color(0xFF0A84FF)
                                  : const Color(0xFF94A3B8),
                              fontWeight: isCurrent
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 12),
            // Legend
            Center(
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 16,
                runSpacing: 8,
                children: [
                  _legendItem(const Color(0xFF10B981), 'Low'),
                  _legendItem(const Color(0xFFF59E0B), 'Moderate'),
                  _legendItem(const Color(0xFFEF4444), 'Peak'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: context.colors.textSecondary),
        ),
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
              Expanded(
                child: Text(
                  'Doctor Availability',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: context.colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _loadingDoctors ? '...' : '${_doctors.length} available',
                style: const TextStyle(
                  color: Color(0xFF0A84FF),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_loadingDoctors)
          const Center(child: CircularProgressIndicator())
        else if (_doctors.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.colors.cardBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Text(
                'No doctor schedule published in Firestore for this hospital yet. You can still join the general queue or book an appointment.',
                style: TextStyle(
                  color: context.colors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
          )
        else
          SizedBox(
            height: 210,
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
      width: 152,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isAvailable
              ? const Color(0xFF10B981).withValues(alpha: 0.3)
              : Colors.grey.withValues(alpha: 0.15),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: context.colors.iceBlue,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  FontAwesomeIcons.userDoctor,
                  color: Color(0xFF0A84FF),
                  size: 22,
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: isAvailable
                        ? const Color(0xFF10B981)
                        : const Color(0xFFF59E0B),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: context.colors.cardBackground,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            d['name'],
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: context.colors.textPrimary,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            d['spec'],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: Color(0xFF0A84FF)),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.star, color: Color(0xFFF59E0B), size: 11),
              const SizedBox(width: 2),
              Text(
                '${d['rating']}',
                style: TextStyle(
                  fontSize: 10,
                  color: context.colors.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${d['years']} yrs',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: context.colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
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
                  color: isAvailable
                      ? const Color(0xFF10B981)
                      : const Color(0xFFF59E0B),
                  size: 9,
                ),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(
                    isAvailable ? 'Now' : d['nextTime'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isAvailable
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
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
          color: context.colors.cardBackground,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
            ),
          ],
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
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.calendar_month,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Book Appointment',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: context.colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Select Date — horizontal 20-day scroll
            Text(
              'Select Date',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.colors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 86,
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
                      width: 56,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF0A84FF)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? Colors.transparent
                              : isToday
                              ? const Color(0xFF0A84FF).withValues(alpha: 0.4)
                              : const Color(0xFFE2E8F0),
                        ),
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
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${d.day}',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: isSelected
                                  ? Colors.white
                                  : isToday
                                  ? const Color(0xFF0A84FF)
                                  : context.colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 18),

            // Select Time — filtered by date
            Text(
              'Select Time',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.colors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (ctx) {
                final slots = _getSlotsForDate(_dates[_selectedDateIndex]);
                if (slots.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: Color(0xFFF59E0B),
                          size: 16,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'No slots available for today. Please select another date.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                        ),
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
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(slots.length, (i) {
                    final isSelected = i == _selectedTimeIndex;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedTimeIndex = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF0A84FF)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: isSelected
                                ? Colors.transparent
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Text(
                          slots[i],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: isSelected
                                ? Colors.white
                                : context.colors.textPrimary,
                          ),
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
            const SizedBox(height: 18),

            // Department dropdown
            Text(
              'Department',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.colors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: context.colors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedDepartment,
                  isExpanded: true,
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Color(0xFF0A84FF),
                  ),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.colors.textPrimary,
                  ),
                  dropdownColor: context.colors.cardBackground,
                  borderRadius: BorderRadius.circular(14),
                  items: _departments
                      .map(
                        (dept) =>
                            DropdownMenuItem(value: dept, child: Text(dept)),
                      )
                      .toList(),
                  onChanged: (val) =>
                      setState(() => _selectedDepartment = val!),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Patient Details
            Text(
              'Patient Details',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.colors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: context.colors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Column(
                children: [
                  // Full Name
                  TextField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    style: TextStyle(
                      fontSize: 14,
                      color: context.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Full Name',
                      hintStyle: TextStyle(color: context.colors.textSecondary),
                      labelText: 'Full Name',
                      labelStyle: TextStyle(
                        fontSize: 11,
                        color: context.colors.textSecondary,
                      ),
                      prefixIcon: const Icon(
                        Icons.person_outline,
                        color: Color(0xFF0A84FF),
                        size: 20,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                  ),
                  Divider(height: 1, color: Theme.of(context).dividerColor),
                  // Phone Number
                  TextField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    style: TextStyle(
                      fontSize: 14,
                      color: context.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: '+91 00000 00000',
                      hintStyle: TextStyle(color: context.colors.textSecondary),
                      labelText: 'Phone Number',
                      labelStyle: TextStyle(
                        fontSize: 11,
                        color: context.colors.textSecondary,
                      ),
                      prefixIcon: const Icon(
                        Icons.phone_outlined,
                        color: Color(0xFF0A84FF),
                        size: 20,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                  ),
                  Divider(height: 1, color: Theme.of(context).dividerColor),
                  // Age
                  TextField(
                    controller: _ageController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      if (!_isJoining) _joinQueue();
                    },
                    style: TextStyle(
                      fontSize: 14,
                      color: context.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Age',
                      hintStyle: TextStyle(color: context.colors.textSecondary),
                      labelText: 'Age',
                      labelStyle: TextStyle(
                        fontSize: 11,
                        color: context.colors.textSecondary,
                      ),
                      prefixIcon: const Icon(
                        Icons.calendar_today_outlined,
                        color: Color(0xFF0A84FF),
                        size: 20,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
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
          color: context.colors.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: context.colors.error.withValues(alpha: 0.25),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.emergency,
                    color: Color(0xFFEF4444),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Emergency Support',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                      Text(
                        '24/7 emergency care available',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                GestureDetector(
                  onTap: () async {
                    final rawPlaceId = widget.place?.placeId ?? '1';
                    final numericId = int.tryParse(rawPlaceId);
                    try {
                      final res = await ApiService.bookHospitalToken(
                        rawPlaceId,
                        placeName: widget.place?.name,
                        isEmergency: true,
                      );
                      if (!mounted) return;
                      if (res == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: const Text(
                              'Failed to activate Emergency Priority Pass. Please try again.',
                            ),
                            backgroundColor: context.colors.error,
                          ),
                        );
                        return;
                      }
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
                            placeId: rawPlaceId,
                            hospitalId: numericId,
                            placeName: widget.place?.name,
                            tokenCode:
                                res['token_number']?.toString() ??
                                'EMERGENCY-E1',
                            tokenPosition: (res['position'] as num?)?.toInt(),
                            isEmergency: true,
                          ),
                        ),
                      );
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Emergency pass failed: $e'),
                          backgroundColor: context.colors.error,
                        ),
                      );
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.flash_on, color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'Emergency Pass',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => launchUrl(Uri.parse('tel:108')),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFEF4444)),
                    ),
                    child: const Text(
                      'Call 108',
                      style: TextStyle(
                        color: Color(0xFFEF4444),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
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
        color: context.colors.cardBackground,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Current Token',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'A-0${_currentToken.toString().padLeft(2, '0')} • $_waitTime',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: context.colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _isJoining ? null : _joinQueue,
              icon: _isJoining
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.add_circle_outline, size: 18),
              label: const Text(
                'Join Queue',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0A84FF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
