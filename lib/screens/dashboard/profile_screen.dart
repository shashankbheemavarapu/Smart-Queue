import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:smart_queue/screens/services/digital_smart_token_wallet_screen.dart';
import 'package:smart_queue/services/api_service.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/theme/theme_provider.dart';
import 'package:smart_queue/widgets/glass_card.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isLoading = true;
  Map<String, dynamic>? _profile;

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  Future<void> _fetchProfile() async {
    setState(() => _isLoading = true);
    final data = await ApiService.getUserProfile();
    if (mounted) {
      setState(() {
        _profile = data;
        _isLoading = false;
      });
    }
  }

  Future<void> _updateProfileField(Map<String, dynamic> updateData) async {
    final updated = await ApiService.updateUserProfile(updateData);
    if (updated != null && mounted) {
      setState(() {
        _profile = updated;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated successfully!'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final name = _profile?['full_name'] ?? 'Alex Johnson';
    final email = _profile?['email'] ?? 'alex.johnson@example.com';
    final phone = _profile?['phone'] ?? '+1 (555) 234-5678';
    final tier = _profile?['member_tier'] ?? 'FastPass VIP';
    final queuesCount = _profile?['queues_completed']?.toString() ?? '24';
    final timeSaved = '${_profile?['time_saved_hours'] ?? 18.5}h';
    final ecoScore = '${_profile?['eco_score'] ?? 98}%';
    final geofenceEnabled = _profile?['geofence_enabled'] ?? true;
    final notifsEnabled = _profile?['notifications_enabled'] ?? true;

    final initials = name.split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join('').toUpperCase();

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(
          'Profile Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold, color: colors.textPrimary),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: Icon(Icons.qr_code_scanner_rounded, color: colors.textPrimary),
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
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Column(
                children: [
                  // ── Profile Header Card ─────────────────────────────────────
                  GlassCard(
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
                                  child: Center(
                                    child: Text(
                                      initials.isEmpty ? 'AJ' : initials,
                                      style: const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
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
                                )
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
                                        icon: Icon(Icons.edit_outlined, size: 18, color: colors.primary),
                                        onPressed: () => _showEditProfileModal(name, email, phone),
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
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.amber.withOpacity(0.4)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.bolt, color: Colors.amber, size: 14),
                                        const SizedBox(width: 4),
                                        Text(
                                          tier,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.amber,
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
                        // Quick Stats Grid
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildStatItem('Queues Joined', queuesCount, colors),
                            _buildStatDivider(colors),
                            _buildStatItem('Hours Saved', timeSaved, colors),
                            _buildStatDivider(colors),
                            _buildStatItem('Eco Score', ecoScore, colors),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Smart Wallet Banner ────────────────────────────────────
                  GestureDetector(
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
                          )
                        ],
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 28),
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
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 16),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ── Settings & Preferences List ─────────────────────────────
                  Container(
                    decoration: BoxDecoration(
                      color: colors.cardBackground,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.02),
                          blurRadius: 20,
                        ),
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
                              _updateProfileField({'geofence_enabled': val});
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
                              _updateProfileField({'notifications_enabled': val});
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
                                  themeProvider.setTheme(value ? ThemeMode.dark : ThemeMode.light);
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

                  // ── Logout Button ──────────────────────────────────────────
                  Container(
                    decoration: BoxDecoration(
                      color: colors.cardBackground,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.02),
                          blurRadius: 20,
                        ),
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
                  const SizedBox(height: 40),
                ],
              ),
            ),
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
    return Container(
      width: 1,
      height: 24,
      color: Colors.grey.withOpacity(0.2),
    );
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
      trailing: trailingWidget ?? Icon(FontAwesomeIcons.chevronRight, size: 14, color: colors.textSecondary),
      onTap: onTap ?? (trailingWidget == null ? () {} : null),
    );
  }

  Widget _buildDivider() {
    return Divider(color: Colors.grey.withOpacity(0.1), height: 1, indent: 60);
  }

  // ── Edit Profile Modal ─────────────────────────────────────────────────────
  void _showEditProfileModal(String currentName, String currentEmail, String currentPhone) {
    final nameCtrl = TextEditingController(text: currentName);
    final emailCtrl = TextEditingController(text: currentEmail);
    final phoneCtrl = TextEditingController(text: currentPhone);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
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
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailCtrl,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneCtrl,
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    _updateProfileField({
                      'full_name': nameCtrl.text,
                      'email': emailCtrl.text,
                      'phone': phoneCtrl.text,
                    });
                  },
                  child: const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Queue History Sheet ────────────────────────────────────────────────────
  void _showQueueHistorySheet() async {
    final history = await ApiService.getUserQueueHistory();

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
                  const Text('Queue Activity History', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const Divider(),
              Expanded(
                child: history.isEmpty
                    ? const Center(child: Text('No queue activity recorded yet.'))
                    : ListView.builder(
                        itemCount: history.length,
                        itemBuilder: (context, index) {
                          final item = history[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: item['status'] == 'ACTIVE' ? Colors.green.withOpacity(0.2) : Colors.blue.withOpacity(0.2),
                                child: Icon(
                                  item['category'] == 'Hospital'
                                      ? Icons.local_hospital
                                      : item['category'] == 'Dining'
                                          ? Icons.restaurant
                                          : Icons.account_balance,
                                  color: item['status'] == 'ACTIVE' ? Colors.green : Colors.blue,
                                  size: 20,
                                ),
                              ),
                              title: Text(item['title'] ?? 'Queue Entry', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text('${item['date_str']} • Wait: ${item['wait_time']}'),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: item['status'] == 'ACTIVE' ? Colors.green : Colors.grey.shade200,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  item['token_number'] ?? 'T-01',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: item['status'] == 'ACTIVE' ? Colors.white : Colors.black87,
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

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
                  const Text('Saved Hospitals & Places', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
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
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: ListTile(
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  item['image_url'] ?? 'https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d?q=80&w=300&auto=format&fit=crop',
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              title: Text(item['title'] ?? 'Place', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(item['subtitle'] ?? 'Location'),
                              trailing: const Icon(Icons.bookmark, color: Colors.blue),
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
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Logged out successfully')),
              );
            },
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
  }
}
