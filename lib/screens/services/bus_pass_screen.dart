import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/models/nearby_place.dart';
import 'package:smart_queue/screens/services/place_details_screen.dart';
import 'package:smart_queue/services/auth_service.dart';
import 'package:smart_queue/services/osm_places_service.dart';
import 'package:smart_queue/theme/app_colors.dart';

/// Bus Pass Services: nearby transit/depot counter discovery, application
/// assistance & document checklist, and renewal date tracking/reminders.
class BusPassScreen extends StatefulWidget {
  final OsmPlacesService? placesService;
  final AuthService? authService;

  const BusPassScreen({
    super.key,
    this.placesService,
    this.authService,
  });

  @override
  State<BusPassScreen> createState() => _BusPassScreenState();
}

class _BusPassScreenState extends State<BusPassScreen> {
  static const String _localRemindersPrefsSlot = 'bus_pass_reminders_v1';

  late final OsmPlacesService _placesService;
  late final AuthService _authService;

  String _selectedPassType = 'Student Pass';
  List<NearbyPlace> _depots = const [];
  bool _loadingDepots = true;
  String? _depotError;

  List<Map<String, dynamic>> _reminders = const [];
  bool _loadingReminders = true;

  static const Map<String, Map<String, dynamic>> _passGuides = {
    'Student Pass': {
      'validity': 'Academic Term / Monthly',
      'summary':
          'Concessional travel pass for school and college students traveling between residence and campus.',
      'docs': [
        'Bonafide / Student ID Card from institution',
        'Aadhaar or Government Photo ID',
        '2 Passport-size photographs',
        'Address proof (ration/utility/rental)',
      ],
      'steps': [
        'Collect signed institution bonafide certificate.',
        'Submit application at your regional transit portal or nearby depot.',
        'Book a depot counter slot below for physical verification / smartcard pickup.',
      ],
    },
    'Monthly Commuter': {
      'validity': '30 Days / Calendar Month',
      'summary':
          'Unlimited point-to-point or zonal city bus travel for daily office and civic commuters.',
      'docs': [
        'Government Photo ID (Aadhaar / Voter ID / PAN)',
        '1 Passport-size photograph (first-time smartcard)',
        'Previous bus pass ID (if renewing)',
      ],
      'steps': [
        'Check zone/route fare slab on the official transport corporation site.',
        'Use the Renewal Tracker below to avoid grace-period lapses.',
        'Reserve a depot counter queue slot if renewing offline.',
      ],
    },
    'Senior Citizen': {
      'validity': 'Annual / Half-Yearly',
      'summary':
          'Subsidized travel pass for citizens aged 60+ with dedicated priority counter verification.',
      'docs': [
        'Age proof (Aadhaar / Senior Citizen Card / Birth Certificate)',
        'Local residence proof',
        '2 Passport-size photographs',
      ],
      'steps': [
        'Carry original age proof for one-time depot verification.',
        'Track annual renewal date in SmartQueue to get due-soon alerts.',
      ],
    },
  };

  @override
  void initState() {
    super.initState();
    _placesService = widget.placesService ?? OsmPlacesService();
    _authService = widget.authService ?? AuthService();
    _loadDepots();
    _loadReminders();
  }

  @override
  void dispose() {
    if (widget.placesService == null) {
      _placesService.dispose();
    }
    super.dispose();
  }

  Future<void> _loadDepots() async {
    setState(() {
      _loadingDepots = true;
      _depotError = null;
    });
    try {
      final pos = await _placesService.getCurrentOrFallbackPosition();
      final places = await _placesService.getNearbyPlaces(
        position: pos,
        categoryType: 'Bus Station',
        radiusInMeters: 15000,
      );
      if (!mounted) return;
      setState(() {
        _depots = places;
        _loadingDepots = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDepots = false;
        _depotError = e is OsmPlacesException
            ? e.message
            : 'Could not load nearby bus stations. Tap Retry.';
      });
    }
  }

  Future<void> _loadReminders() async {
    setState(() => _loadingReminders = true);
    final uid = _authService.currentUserId;
    if (uid != null && Firebase.apps.isNotEmpty) {
      try {
        final snap = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('bus_pass_reminders')
            .orderBy('expiryIso')
            .get();
        if (!mounted) return;
        setState(() {
          _reminders = snap.docs
              .map((d) => {'id': d.id, ...d.data()})
              .toList();
          _loadingReminders = false;
        });
        return;
      } catch (_) {}
    }

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_localRemindersPrefsSlot);
    final decoded = raw != null && raw.isNotEmpty
        ? (json.decode(raw) as List<dynamic>)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList()
        : <Map<String, dynamic>>[];
    if (!mounted) return;
    setState(() {
      _reminders = decoded;
      _loadingReminders = false;
    });
  }

  Future<void> _saveReminder({
    required String passLabel,
    required String passNumber,
    required DateTime expiryDate,
  }) async {
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final entry = <String, dynamic>{
      'id': id,
      'passType': _selectedPassType,
      'passLabel': passLabel.trim(),
      'passNumber': passNumber.trim(),
      'expiryIso': expiryDate.toIso8601String(),
      'createdAtIso': DateTime.now().toIso8601String(),
    };

    final uid = _authService.currentUserId;
    if (uid != null && Firebase.apps.isNotEmpty) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('bus_pass_reminders')
          .doc(id)
          .set({
        ...entry,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      final prefs = await SharedPreferences.getInstance();
      final next = [..._reminders, entry];
      await prefs.setString(_localRemindersPrefsSlot, json.encode(next));
    }

    await _loadReminders();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Renewal reminder saved for ${DateFormat('MMM d, yyyy').format(expiryDate)}.',
        ),
        backgroundColor: context.colors.success,
      ),
    );
  }

  Future<void> _deleteReminder(String id) async {
    final uid = _authService.currentUserId;
    if (uid != null && Firebase.apps.isNotEmpty) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('bus_pass_reminders')
          .doc(id)
          .delete();
    } else {
      final prefs = await SharedPreferences.getInstance();
      final next = _reminders.where((r) => r['id'] != id).toList();
      await prefs.setString(_localRemindersPrefsSlot, json.encode(next));
    }
    await _loadReminders();
  }

  Future<void> _openAddReminderDialog() async {
    final labelCtrl = TextEditingController(text: _selectedPassType);
    final numberCtrl = TextEditingController();
    DateTime pickedDate = DateTime.now().add(const Duration(days: 25));

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Track Bus Pass Renewal'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: labelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Pass Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: numberCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Pass / Card ID (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_available),
                  title: Text(
                    'Expiry: ${DateFormat('MMM d, yyyy').format(pickedDate)}',
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: pickedDate,
                        firstDate: now.subtract(const Duration(days: 30)),
                        lastDate: now.add(const Duration(days: 730)),
                      );
                      if (d != null) setDialogState(() => pickedDate = d);
                    },
                    child: const Text('Pick Date'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (labelCtrl.text.trim().isEmpty) return;
                Navigator.pop(dialogCtx, true);
              },
              child: const Text('Save Reminder'),
            ),
          ],
        ),
      ),
    );

    final label = labelCtrl.text;
    final number = numberCtrl.text;
    labelCtrl.dispose();
    numberCtrl.dispose();

    if (saved == true) {
      await _saveReminder(
        passLabel: label,
        passNumber: number,
        expiryDate: pickedDate,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final guide = _passGuides[_selectedPassType]!;
    final docs = (guide['docs'] as List).cast<String>();
    final steps = (guide['steps'] as List).cast<String>();

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(
          'Bus Pass Services',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: colors.cardBackground,
        elevation: 0,
        iconTheme: IconThemeData(color: colors.textPrimary),
      ),
      body: DesktopScrollbar(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: ResponsiveCenter(
            maxWidth: 1120,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: colors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Informational Guidance, Renewal Tracker & Depot Counter Booking: '
                          'Official government bus pass issuance happens at your regional transit portal or counter.',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Pass Category & Application Assistance',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: _passGuides.keys.map((type) {
                    final active = _selectedPassType == type;
                    return ChoiceChip(
                      label: Text(type),
                      selected: active,
                      onSelected: (_) =>
                          setState(() => _selectedPassType = type),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Card(
                  color: colors.cardBackground,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                _selectedPassType,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                            Chip(
                              label: Text('${guide['validity']}'),
                              side: BorderSide.none,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${guide['summary']}',
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 13.5,
                          ),
                        ),
                        const Divider(height: 24),
                        Text(
                          'Required Documents Checklist',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...docs.map(
                          (doc) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                  color: colors.success,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    doc,
                                    style: TextStyle(color: colors.textPrimary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'How to Apply / Renew',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...steps.asMap().entries.map(
                              (e) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Text(
                                  '${e.key + 1}. ${e.value}',
                                  style: TextStyle(color: colors.textSecondary),
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Renewal Date Tracker',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _openAddReminderDialog,
                      icon: const Icon(Icons.add_alarm, size: 18),
                      label: const Text('Add Reminder'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_loadingReminders)
                  const Center(child: CircularProgressIndicator())
                else if (_reminders.isEmpty)
                  Card(
                    color: colors.cardBackground,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'No bus pass renewal dates saved yet. Tap "Add Reminder" to track expiry.',
                        style: TextStyle(color: colors.textSecondary),
                      ),
                    ),
                  )
                else
                  ..._reminders.map((rem) {
                    final exp = DateTime.tryParse(
                          rem['expiryIso']?.toString() ?? '',
                        ) ??
                        DateTime.now();
                    final daysLeft = exp.difference(DateTime.now()).inDays;
                    final urgent = daysLeft <= 7;
                    return Card(
                      color: colors.cardBackground,
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: (urgent
                                  ? colors.error
                                  : colors.success)
                              .withValues(alpha: 0.14),
                          child: FaIcon(
                            FontAwesomeIcons.bus,
                            size: 16,
                            color: urgent ? colors.error : colors.success,
                          ),
                        ),
                        title: Text(
                          '${rem['passLabel']}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'Expires ${DateFormat('MMM d, yyyy').format(exp)} • '
                          '${daysLeft < 0 ? 'Expired ${-daysLeft}d ago' : '$daysLeft days left'}'
                          '${(rem['passNumber']?.toString().isNotEmpty == true) ? ' • ID: ${rem['passNumber']}' : ''}',
                          style: TextStyle(
                            color: urgent ? colors.error : colors.textSecondary,
                          ),
                        ),
                        trailing: IconButton(
                          icon: Icon(Icons.delete_outline, color: colors.error),
                          onPressed: () =>
                              _deleteReminder(rem['id'].toString()),
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 24),
                Text(
                  'Nearby Bus Depots & Pass Counters (OSM)',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                if (_loadingDepots)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_depotError != null)
                  Card(
                    color: colors.cardBackground,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text(
                            _depotError!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.textSecondary),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: _loadDepots,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_depots.isEmpty)
                  Card(
                    color: colors.cardBackground,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'No bus stations found within 15 km on OpenStreetMap.',
                        style: TextStyle(color: colors.textSecondary),
                      ),
                    ),
                  )
                else
                  ResponsiveGrid.builder(
                    maxCrossAxisExtent: context.isMobile ? 540 : 360,
                    mainAxisExtent: 128,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    itemCount: _depots.length.clamp(0, 12),
                    itemBuilder: (context, index) {
                      final depot = _depots[index];
                      return Card(
                        color: colors.cardBackground,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(14),
                          leading: CircleAvatar(
                            backgroundColor: colors.iceBlue,
                            child: FaIcon(
                              FontAwesomeIcons.busSimple,
                              color: colors.primary,
                              size: 16,
                            ),
                          ),
                          title: Text(
                            depot.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: colors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            '${depot.address} • ${depot.distanceInKm.toStringAsFixed(1)} km',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                          ),
                          trailing: Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 15,
                            color: colors.primary,
                          ),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PlaceDetailsScreen(place: depot),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
