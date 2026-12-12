import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/models/queue_token_model.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/screens/tracking/live_queue_tracking_screen.dart';
import 'package:smart_queue/theme/app_colors.dart';

class DigitalSmartTokenWalletScreen extends StatefulWidget {
  const DigitalSmartTokenWalletScreen({super.key});

  @override
  State<DigitalSmartTokenWalletScreen> createState() =>
      _DigitalSmartTokenWalletScreenState();
}

class _DigitalSmartTokenWalletScreenState
    extends State<DigitalSmartTokenWalletScreen> {
  final QueueRepository _queueRepo = QueueRepository();
  int _selectedTokenIndex = 0;

  List<QueueTokenModel> _demoFallbackTokens() {
    final now = DateTime.now();
    return [
      QueueTokenModel(
        tokenId: 'DEMO-TKN-001',
        userId: 'demo',
        placeId: 'sample_hospital_apollo',
        rawPlaceId: 'sample_hospital_apollo',
        placeName: 'City Hospital (Demo data)',
        category: 'Hospital',
        queueType: 'General Consultation',
        tokenNumber: 'H-42',
        positionNumber: 42,
        status: 'waiting',
        estimatedWaitMinutes: 15,
        isEmergency: false,
        patientName: 'Guest',
        createdAt: now,
      ),
      QueueTokenModel(
        tokenId: 'DEMO-TKN-002',
        userId: 'demo',
        placeId: 'sample_temple_tirumala',
        rawPlaceId: 'sample_temple_tirumala',
        placeName: 'Main Temple (Demo data)',
        category: 'Temple',
        queueType: 'Special Darshan',
        tokenNumber: 'T-108',
        positionNumber: 108,
        status: 'waiting',
        estimatedWaitMinutes: 10,
        isEmergency: false,
        patientName: 'Guest',
        createdAt: now,
      ),
    ];
  }

  Color _colorForToken(BuildContext context, QueueTokenModel token) {
    if (token.status == 'cancelled') return context.colors.textSecondary;
    if (token.isEmergency) return context.colors.error;
    switch (token.category.toLowerCase()) {
      case 'temple':
        return const Color(0xFFF59E0B);
      case 'restaurant':
        return const Color(0xFFEA580C);
      case 'govt office':
        return context.colors.warning;
      default:
        return context.colors.primary;
    }
  }

  bool _isCancelling = false;

  Future<void> _confirmAndCancelToken(QueueTokenModel token) async {
    if (_isCancelling) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Cancel Token ${token.tokenNumber}?'),
        content: Text(
          'This will release your spot in the ${token.placeName} queue and update the waiting count.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep Token'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cancel Token'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isCancelling = true);
    try {
      await _queueRepo.cancelToken(token.tokenId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Token ${token.tokenNumber} cancelled.'),
          backgroundColor: context.colors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not cancel token: $e'),
          backgroundColor: context.colors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  Future<void> _shareToken(List<QueueTokenModel> tokens) async {
    if (tokens.isEmpty) return;
    final token = tokens[_selectedTokenIndex.clamp(0, tokens.length - 1)];
    final summary =
        'SmartQueue Token ${token.tokenNumber} • ${token.placeName} (${token.queueType}) • Est. Wait: ${token.estimatedWaitMinutes} mins • ID: ${token.tokenId}';
    await Clipboard.setData(ClipboardData(text: summary));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Token ${token.tokenNumber} copied to clipboard!'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isOfflineDemo = Firebase.apps.isEmpty;

    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        title: Text(
          'Smart Wallet',
          style: TextStyle(
            color: context.colors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: context.colors.textPrimary),
      ),
      body: StreamBuilder<List<QueueTokenModel>>(
        stream: isOfflineDemo
            ? Stream.value(_demoFallbackTokens())
            : _queueRepo.watchMyTokens(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Failed to load your wallet tokens: ${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.colors.error),
                ),
              ),
            );
          }

          final tokens = snapshot.data ?? const [];

          return DesktopScrollbar(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 32),
              child: ResponsiveCenter(
                maxWidth: 1200,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              isOfflineDemo
                                  ? 'Active Tokens (Demo data)'
                                  : 'Active Tokens',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: context.colors.textPrimary,
                              ),
                            ),
                          ),
                          if (tokens.isNotEmpty)
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: TextButton.icon(
                                onPressed: () => _shareToken(tokens),
                                icon: Icon(
                                  Icons.share,
                                  color: context.colors.primary,
                                ),
                                label: Text(
                                  'Share Token',
                                  style: TextStyle(
                                    color: context.colors.primary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (tokens.isEmpty)
                      Card(
                        color: context.colors.cardBackground,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            children: [
                              Icon(
                                Icons.qr_code_2_rounded,
                                size: 56,
                                color: context.colors.primary,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Your Token Wallet is Empty',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: context.colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Join any nearby hospital, temple, restaurant, or civic office queue to store live digital QR tokens here.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: context.colors.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ResponsiveGrid.builder(
                        maxCrossAxisExtent: context.isMobile ? 560 : 380,
                        mainAxisExtent: 645,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        itemCount: tokens.length,
                        itemBuilder: (context, index) {
                          final token = tokens[index];
                          return ResponsiveHoverCard(
                            borderRadius: BorderRadius.circular(32),
                            onTap: () {
                              setState(() => _selectedTokenIndex = index);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => LiveQueueTrackingScreen(
                                    placeId: token.placeId,
                                    placeName: token.placeName,
                                    tokenCode: token.tokenNumber,
                                    tokenPosition: token.positionNumber,
                                    isEmergency: token.isEmergency,
                                  ),
                                ),
                              );
                            },
                            child: _buildTokenCard(
                              token,
                              allowCancel: !isOfflineDemo && token.isActive,
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTokenCard(QueueTokenModel token, {bool allowCancel = false}) {
    final color = _colorForToken(context, token);
    final issuedTime = DateFormat('MMM d, h:mm a').format(token.createdAt);

    return Container(
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        color: color.withOpacity(0.08),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.18),
            blurRadius: 30,
            offset: const Offset(0, 15),
          ),
        ],
        border: Border.all(color: color.withOpacity(0.3), width: 1.5),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(30),
                topRight: Radius.circular(30),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        token.placeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        token.queueType,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.9),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    token.status.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: context.colors.cardBackground,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(32),
                  bottomRight: Radius.circular(32),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Token Number',
                              style: TextStyle(
                                color: context.colors.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                token.tokenNumber,
                                style: TextStyle(
                                  color: context.colors.textPrimary,
                                  fontSize: 34,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Est. Wait Time',
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: context.colors.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                '${token.estimatedWaitMinutes} mins',
                                style: TextStyle(
                                  color: color,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Hero(
                    tag: 'qr-${token.tokenId}',
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: QrImageView(
                        data: token.tokenId,
                        version: QrVersions.auto,
                        size: 140.0,
                        eyeStyle: QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: color,
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.circle,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 15,
                        color: context.colors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Issued $issuedTime',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.colors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (allowCancel) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isCancelling
                            ? null
                            : () => _confirmAndCancelToken(token),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.colors.error,
                          side: BorderSide(
                            color: context.colors.error.withValues(alpha: 0.45),
                          ),
                        ),
                        icon: const Icon(Icons.cancel_outlined, size: 16),
                        label: const Text('Cancel Token'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
