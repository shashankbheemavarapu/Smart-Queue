import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/main.dart' show AuthGate;
import 'package:smart_queue/screens/services/digital_smart_token_wallet_screen.dart';
import 'package:smart_queue/services/api_service.dart';
import 'package:smart_queue/services/auth_service.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/theme/theme_provider.dart';
import 'package:smart_queue/widgets/glass_card.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();
  bool _isLoading = true;
  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _stats;

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  Future<void> _fetchProfile() async {
    setState(() => _isLoading = true);
    final data = await ApiService.getUserProfile();
    final stats = await ApiService.getDashboardStats();
    if (mounted) {
      setState(() {
        _profile = data;
        _stats = stats;
        _isLoading = false;
      });
    }
  }

  Future<void> _updateProfileField(Map<String, dynamic> updateData) async {
    final previousProfile = _profile == null
        ? null
        : Map<String, dynamic>.from(_profile!);
    setState(() {
      _profile = {...?_profile, ...updateData};
    });

    final updated = await ApiService.updateUserProfile(updateData);
    if (!mounted) return;

    if (updated != null) {
      setState(() {
        _profile = updated;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated successfully!'),
          duration: Duration(seconds: 2),
        ),
      );
    } else {
      setState(() {
        _profile = previousProfile;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Failed to update profile. Changes reverted.'),
          backgroundColor: context.colors.error,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final authUser = Firebase.apps.isNotEmpty
        ? FirebaseAuth.instance.currentUser
        : null;

    final name = (_profile?['full_name'] as String?)?.trim().isNotEmpty == true
        ? _profile!['full_name'] as String
        : ((_profile?['fullName'] as String?)?.trim().isNotEmpty == true
              ? _profile!['fullName'] as String
              : (authUser?.displayName?.trim().isNotEmpty == true
                    ? authUser!.displayName!
                    : (authUser?.isAnonymous == true
                          ? 'Guest User'
                          : 'SmartQueue User')));
    final email = (_profile?['email'] as String?)?.trim().isNotEmpty == true
        ? _profile!['email'] as String
        : (authUser?.email?.trim().isNotEmpty == true
              ? authUser!.email!
              : (authUser?.isAnonymous == true
                    ? 'Signed in anonymously'
                    : 'Not signed in'));
    final phone = (_profile?['phone'] as String?)?.trim().isNotEmpty == true
        ? _profile!['phone'] as String
        : (authUser?.phoneNumber ?? 'Add phone number');
    final photoUrl = (_profile?['photoUrl'] as String?) ?? authUser?.photoURL;
    final tier =
        _profile?['memberTier']?.toString() ??
        _profile?['member_tier']?.toString() ??
        (authUser?.isAnonymous == true ? 'Guest Access' : 'FastPass Member');
    final queuesCount = (_stats?['queues_joined'] ?? 0).toString();
    final timeSaved = (_stats?['time_saved'] ?? '0m').toString();
    final aiScore = (_stats?['ai_score'] ?? 0).toString();
    final geofenceEnabled =
        (_profile?['geofenceEnabled'] ?? _profile?['geofence_enabled'] ?? true)
            as bool;
    final notifsEnabled =
        (_profile?['notificationsEnabled'] ??
                _profile?['notifications_enabled'] ??
                true)
            as bool;

    final initials = name
        .split(' ')
        .map((e) => e.isNotEmpty ? e[0] : '')
        .take(2)
        .join('')
        .toUpperCase();

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(
          'Profile Dashboard',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: colors.textPrimary,
          ),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: Icon(
              Icons.qr_code_scanner_rounded,
              color: colors.textPrimary,
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const DigitalSmartTokenWalletScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : DesktopScrollbar(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: context.isDesktop
                    ? ResponsiveCenter(
                        maxWidth: 1120,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: _buildProfileHeaderCard(
                                colors,
                                name: name,
                                email: email,
                                phone: phone,
                                photoUrl: photoUrl,
                                tier: tier,
                                initials: initials,
                                queuesCount: queuesCount,
                                timeSaved: timeSaved,
                                ecoScore: aiScore,
                              ),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              flex: 7,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 720,
                                ),
                                child: _buildSettingsColumn(
                                  context,
                                  colors,
                                  geofenceEnabled: geofenceEnabled,
                                  notifsEnabled: notifsEnabled,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ResponsiveCenter(
                        maxWidth: 720,
                        child: Column(
                          children: [
                            _buildProfileHeaderCard(
                              colors,
                              name: name,
                              email: email,
                              phone: phone,
                              photoUrl: photoUrl,
                              tier: tier,
                              initials: initials,
                              queuesCount: queuesCount,
                              timeSaved: timeSaved,
                              ecoScore: aiScore,
                            ),
                            const SizedBox(height: 20),
                            _buildSettingsColumn(
                              context,
                              colors,
                              geofenceEnabled: geofenceEnabled,
                              notifsEnabled: notifsEnabled,
                            ),
                            const SizedBox(height: 80),
                          ],
                        ),
                      ),
              ),
            ),
    );
  }

  Widget _buildProfileHeaderCard(
    AppThemeColors colors, {
    required String name,
    required String email,
    required String phone,
    String? photoUrl,
    required String tier,
    required String initials,
    required String queuesCount,
    required String timeSaved,
    required String ecoScore,
  }) {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              Stack(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [colors.primary, colors.secondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: ClipOval(
                      child: (photoUrl != null && photoUrl.trim().isNotEmpty)
                          ? Image.network(
                              photoUrl,
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Center(
                                child: Text(
                                  initials.isEmpty ? 'SQ' : initials,
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            )
                          : Center(
                              child: Text(
                                initials.isEmpty ? 'SQ' : initials,
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.blue,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check,
                        color: Colors.white,
                        size: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: colors.primary,
                          ),
                          onPressed: () =>
                              _showEditProfileModal(name, email, phone),
                        ),
                      ],
                    ),
                    Text(
                      email,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.amber.withOpacity(0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.bolt, color: Colors.amber, size: 14),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              tier,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(height: 1),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Expanded(
                child: _buildStatItem('Queues Joined', queuesCount, colors),
              ),
              _buildStatDivider(colors),
              Expanded(child: _buildStatItem('Time Saved', timeSaved, colors)),
              _buildStatDivider(colors),
              Expanded(child: _buildStatItem('AI Score', ecoScore, colors)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsColumn(
    BuildContext context,
    AppThemeColors colors, {
    required bool geofenceEnabled,
    required bool notifsEnabled,
  }) {
    return Column(
      children: [
        ResponsiveHoverCard(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const DigitalSmartTokenWalletScreen(),
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [colors.primary, colors.secondary],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withOpacity(0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.account_balance_wallet_rounded,
                  color: Colors.white,
                  size: 28,
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Digital Token Wallet',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'View active tokens & scannable QR passes',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Container(
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 20),
            ],
          ),
          child: Column(
            children: [
              _buildListTile(
                context,
                FontAwesomeIcons.clockRotateLeft,
                'Queue Activity History',
                subtitle: 'View past tokens & appointments',
                onTap: _showQueueHistorySheet,
              ),
              _buildDivider(),
              _buildListTile(
                context,
                FontAwesomeIcons.bookmark,
                'Saved Hospitals & Places',
                subtitle: 'Quick access to favorites',
                onTap: _showSavedServicesSheet,
              ),
              _buildDivider(),
              _buildListTile(
                context,
                FontAwesomeIcons.locationDot,
                'Proximity Geo-Fence Alerts',
                subtitle: 'Auto-alert within 500m zone',
                trailingWidget: Switch(
                  value: geofenceEnabled,
                  onChanged: (val) {
                    _updateProfileField({'geofenceEnabled': val});
                  },
                  activeTrackColor: colors.primary.withOpacity(0.5),
                  activeColor: colors.primary,
                ),
              ),
              _buildDivider(),
              _buildListTile(
                context,
                FontAwesomeIcons.bell,
                'Push Notifications',
                subtitle: 'Queue status & delay updates',
                trailingWidget: Switch(
                  value: notifsEnabled,
                  onChanged: (val) {
                    _updateProfileField({'notificationsEnabled': val});
                  },
                  activeTrackColor: colors.primary.withOpacity(0.5),
                  activeColor: colors.primary,
                ),
              ),
              _buildDivider(),
              Consumer<ThemeProvider>(
                builder: (context, themeProvider, child) {
                  return ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.iceBlue,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        themeProvider.themeMode == ThemeMode.dark
                            ? FontAwesomeIcons.moon
                            : FontAwesomeIcons.sun,
                        color: colors.primary,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      'Dark Mode Theme',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      themeProvider.themeMode == ThemeMode.dark
                          ? 'Night mode active'
                          : 'Light mode active',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    trailing: Switch(
                      value: themeProvider.themeMode == ThemeMode.dark,
                      onChanged: (value) {
                        themeProvider.setTheme(
                          value ? ThemeMode.dark : ThemeMode.light,
                        );
                      },
                      activeTrackColor: colors.primary.withOpacity(0.5),
                      activeColor: colors.primary,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Container(
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 20),
            ],
          ),
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.error.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                FontAwesomeIcons.arrowRightFromBracket,
                color: colors.error,
                size: 18,
              ),
            ),
            title: Text(
              'Log Out',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: colors.error,
              ),
            ),
            onTap: () => _showLogoutConfirmation(context),
          ),
        ),
      ],
    );
  }

  // ── Stat Item Builder ──────────────────────────────────────────────────────
  Widget _buildStatItem(String label, String value, AppThemeColors colors) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: colors.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: colors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildStatDivider(AppThemeColors colors) {
    return Container(width: 1, height: 24, color: Colors.grey.withOpacity(0.2));
  }

  Widget _buildListTile(
    BuildContext context,
    IconData icon,
    String title, {
    String? subtitle,
    Widget? trailingWidget,
    VoidCallback? onTap,
  }) {
    final colors = context.colors;

    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.iceBlue,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: colors.primary, size: 18),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: colors.textPrimary,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            )
          : null,
      trailing: trailingWidget ??
          (onTap != null
              ? Icon(
                  FontAwesomeIcons.chevronRight,
                  size: 14,
                  color: colors.textSecondary,
                )
              : null),
      onTap: onTap,
    );
  }

  Widget _buildDivider() {
    return Divider(color: Colors.grey.withOpacity(0.1), height: 1, indent: 60);
  }

  // ── Edit Profile Modal ─────────────────────────────────────────────────────
  void _showEditProfileModal(
    String currentName,
    String currentEmail,
    String currentPhone,
  ) {
    showAdaptiveSheet(
      context: context,
      builder: (context) => _EditProfileSheet(
        currentName: currentName,
        currentEmail: currentEmail,
        currentPhone: currentPhone,
        onSave: (data) => _updateProfileField(data),
      ),
    );
  }

  // ── Queue History Sheet ────────────────────────────────────────────────────
  void _showQueueHistorySheet() async {
    final history = await ApiService.getUserQueueHistory();

    if (!mounted) return;

    showAdaptiveSheet(
      context: context,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.65,
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Queue Activity History',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: history.isEmpty
                    ? const Center(
                        child: Text('No queue activity recorded yet.'),
                      )
                    : ListView.builder(
                        itemCount: history.length,
                        itemBuilder: (context, index) {
                          final item = history[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: item['status'] == 'ACTIVE'
                                    ? Colors.green.withOpacity(0.2)
                                    : Colors.blue.withOpacity(0.2),
                                child: Icon(
                                  item['category'] == 'Hospital'
                                      ? Icons.local_hospital
                                      : item['category'] == 'Dining'
                                      ? Icons.restaurant
                                      : Icons.account_balance,
                                  color: item['status'] == 'ACTIVE'
                                      ? Colors.green
                                      : Colors.blue,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                item['title'] ?? 'Queue Entry',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                '${item['date_str']} • Wait: ${item['wait_time']}',
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: item['status'] == 'ACTIVE'
                                      ? Colors.green
                                      : Theme.of(context).dividerColor,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  item['token_number'] ?? 'T-01',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: item['status'] == 'ACTIVE'
                                        ? Colors.white
                                        : context.colors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Saved Services Sheet ───────────────────────────────────────────────────
  void _showSavedServicesSheet() async {
    final services = await ApiService.getSavedServices();

    if (!mounted) return;

    showAdaptiveSheet(
      context: context,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.65,
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Saved Hospitals & Places',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: services.isEmpty
                    ? const Center(child: Text('No saved places found.'))
                    : ListView.builder(
                        itemCount: services.length,
                        itemBuilder: (context, index) {
                          final item = services[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: ListTile(
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child:
                                    (item['image_url'] != null &&
                                        item['image_url'].toString().isNotEmpty)
                                    ? Image.network(
                                        item['image_url'].toString(),
                                        width: 48,
                                        height: 48,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Container(
                                          width: 48,
                                          height: 48,
                                          color: context.colors.iceBlue,
                                          child: Icon(
                                            Icons.location_city_rounded,
                                            color: context.colors.primary,
                                          ),
                                        ),
                                      )
                                    : Container(
                                        width: 48,
                                        height: 48,
                                        color: context.colors.iceBlue,
                                        child: Icon(
                                          Icons.location_city_rounded,
                                          color: context.colors.primary,
                                        ),
                                      ),
                              ),
                              title: Text(
                                item['title'] ?? 'Place',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(item['subtitle'] ?? 'Location'),
                              trailing: const Icon(
                                Icons.bookmark,
                                color: Colors.blue,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showLogoutConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log Out'),
        content: const Text('Are you sure you want to log out of SmartQueue?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(context);
              await _authService.signOut();
              if (!mounted) return;
              Navigator.of(this.context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const AuthGate()),
                (route) => false,
              );
            },
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  final String currentName;
  final String currentEmail;
  final String currentPhone;
  final ValueChanged<Map<String, dynamic>> onSave;

  const _EditProfileSheet({
    required this.currentName,
    required this.currentEmail,
    required this.currentPhone,
    required this.onSave,
  });

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.currentName);
    _emailCtrl = TextEditingController(text: widget.currentEmail);
    _phoneCtrl = TextEditingController(text: widget.currentPhone);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Edit Profile Details',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameCtrl,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Full Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _emailCtrl,
            textInputAction: TextInputAction.next,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email Address',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phoneCtrl,
            textInputAction: TextInputAction.done,
            keyboardType: TextInputType.phone,
            onSubmitted: (_) {
              Navigator.pop(context);
              widget.onSave({
                'full_name': _nameCtrl.text,
                'email': _emailCtrl.text,
                'phone': _phoneCtrl.text,
              });
            },
            decoration: const InputDecoration(
              labelText: 'Phone Number',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.pop(context);
                widget.onSave({
                  'full_name': _nameCtrl.text,
                  'email': _emailCtrl.text,
                  'phone': _phoneCtrl.text,
                });
              },
              child: const Text(
                'Save Changes',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
