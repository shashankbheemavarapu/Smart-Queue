import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:percent_indicator/percent_indicator.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/models/queue_token_model.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/services/notification_service.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/widgets/glass_card.dart';

class LiveQueueTrackingScreen extends StatefulWidget {
  final String? placeId;
  final int? hospitalId;
  final String? placeName;
  final String? tokenCode;
  final int? tokenPosition;
  final bool isEmergency;

  const LiveQueueTrackingScreen({
    super.key,
    this.placeId,
    this.hospitalId,
    this.placeName,
    this.tokenCode,
    this.tokenPosition,
    this.isEmergency = false,
  });

  @override
  State<LiveQueueTrackingScreen> createState() =>
      _LiveQueueTrackingScreenState();
}

class _LiveQueueTrackingScreenState extends State<LiveQueueTrackingScreen>
    with TickerProviderStateMixin {
  final QueueRepository _queueRepo = QueueRepository();
  late AnimationController _pulseController;

  int _peopleAhead = 0;
  double _progress = 0.25;
  int _avgServiceMinutes = 5;
  late String _userToken;
  String? _activePlaceId;
  String? _activePlaceName;
  String? _activeTokenId;
  int? _userPosition;
  String? _nowServingDisplay;
  bool _hasActiveToken = false;
  bool _isDemoFallback = false;
  bool _isCancelling = false;
  bool _notifiedProximity = false;

  StreamSubscription<List<QueueTokenModel>>? _tokensSub;
  StreamSubscription? _queueSub;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _activePlaceId = widget.placeId ?? widget.hospitalId?.toString();
    _activePlaceName = widget.placeName;
    _userPosition = widget.tokenPosition;
    _userToken =
        widget.tokenCode ??
        (widget.isEmergency ? 'EMERGENCY-E1' : 'No Active Token');
    _hasActiveToken = widget.tokenCode != null || _activePlaceId != null;

    if (Firebase.apps.isEmpty) {
      // Offline/widget-test fallback clearly labeled as demo data.
      _isDemoFallback = true;
      _hasActiveToken = true;
      _userToken =
          widget.tokenCode ?? (widget.isEmergency ? 'EMERGENCY-E1' : 'A-43');
      _peopleAhead = widget.isEmergency ? 1 : 6;
      _progress = widget.isEmergency ? 0.9 : 0.65;
      _nowServingDisplay = widget.isEmergency ? 'EMERGENCY-E0' : 'A-37';
      return;
    }

    if (_activePlaceId != null) {
      _subscribeToQueue(_activePlaceId!);
    }

    _tokensSub = _queueRepo.watchMyTokens().listen((tokens) {
      if (!mounted || tokens.isEmpty) return;
      final waiting = tokens.where((t) => t.isActive).toList();
      if (waiting.isEmpty) {
        if (widget.tokenCode == null) {
          setState(() {
            _hasActiveToken = false;
            _activeTokenId = null;
          });
        }
        return;
      }

      final match = widget.tokenCode != null
          ? waiting.firstWhere(
              (t) => t.tokenNumber == widget.tokenCode,
              orElse: () => waiting.first,
            )
          : waiting.first;

      if (widget.tokenCode != null &&
          _activePlaceId != null &&
          match.placeId == QueueRepository.docIdFor(_activePlaceId!) &&
          match.tokenNumber == widget.tokenCode) {
        if (_activeTokenId != match.tokenId) {
          setState(() => _activeTokenId = match.tokenId);
        }
        return;
      }

      if (widget.tokenCode == null || _activePlaceId == null) {
        final placeChanged = _activePlaceId != match.placeId;
        setState(() {
          _hasActiveToken = true;
          _activeTokenId = match.tokenId;
          _userToken = match.tokenNumber;
          _userPosition = match.positionNumber;
          _activePlaceId = match.placeId;
          _activePlaceName = match.placeName;
        });
        if (placeChanged) {
          _subscribeToQueue(match.placeId);
        }
      }
    });
  }

  void _subscribeToQueue(String placeId) {
    _queueSub?.cancel();
    _queueSub = _queueRepo.watchQueue(placeId).listen((queue) {
      if (!mounted || queue == null) return;
      final myPos = _userPosition ?? _parseNumericSuffix(_userToken);
      final ahead = myPos != null
          ? math.max(0, myPos - queue.nowServingNumber - 1)
          : queue.waitingCount;
      final ratio = (myPos != null && myPos > 0)
          ? (queue.nowServingNumber / myPos).clamp(0.08, 1.0)
          : 0.35;
      setState(() {
        _avgServiceMinutes = queue.avgServiceMinutes;
        _activePlaceName ??= queue.placeName;
        _nowServingDisplay = queue.nowServingToken;
        _peopleAhead = widget.isEmergency ? 0 : ahead;
        _progress = widget.isEmergency ? 0.95 : ratio;
      });
      if (!_isDemoFallback && !_notifiedProximity && ahead <= 3) {
        _notifiedProximity = true;
        NotificationService.instance.emitInAppAlert(
          title: ahead == 0 ? 'Your Turn Now!' : 'Turn Approaching',
          body: ahead == 0
              ? 'Token $_userToken is now being called at ${_activePlaceName ?? 'counter'}.'
              : 'You are $ahead position(s) away for $_userToken.',
          kind: 'turn_alert',
        );
      }
    });
  }

  int? _parseNumericSuffix(String token) {
    final m = RegExp(r'(\d+)$').firstMatch(token);
    return m != null ? int.tryParse(m.group(1)!) : null;
  }

  String get _nowServingToken {
    if (_nowServingDisplay != null) return _nowServingDisplay!;
    if (widget.isEmergency || _userToken.startsWith('EMERGENCY')) {
      return _peopleAhead <= 1 ? 'NEXT' : 'EMERGENCY-E0';
    }
    return 'Active';
  }

  (String, IconData, Color) get _liveAlert {
    if (widget.isEmergency) {
      return (
        'EMERGENCY PRIORITY PASS ACTIVE: Proceed directly to priority counter.',
        FontAwesomeIcons.kitMedical,
        Colors.red,
      );
    }
    if (_peopleAhead == 0 && _hasActiveToken) {
      return (
        'It is your turn now! Please proceed to the counter.',
        FontAwesomeIcons.bullhorn,
        context.colors.error,
      );
    }
    if (_peopleAhead <= 3 && _hasActiveToken) {
      return (
        'You are $_peopleAhead tokens away! Keep your QR pass ready.',
        FontAwesomeIcons.fileLines,
        context.colors.warning,
      );
    }
    return (
      'Live counter updates active via Firestore snapshots.',
      FontAwesomeIcons.bolt,
      context.colors.success,
    );
  }

  @override
  void dispose() {
    _tokensSub?.cancel();
    _queueSub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = context.isMobile;
    final bottomClearance = isMobile
        ? MediaQuery.of(context).padding.bottom + 104
        : 32.0;

    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        title: Text(
          _activePlaceName != null
              ? 'Live • $_activePlaceName'
              : (widget.hospitalId != null
                    ? 'Live Tracking • #${widget.hospitalId}'
                    : 'Live Tracking'),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: context.colors.textPrimary,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              return Container(
                margin: const EdgeInsets.only(right: 16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: context.colors.success.withOpacity(
                    0.1 + (0.1 * _pulseController.value),
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: context.colors.success),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: context.colors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _isDemoFallback ? 'Demo Data' : 'LIVE',
                      style: TextStyle(
                        color: context.colors.success,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: DesktopScrollbar(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 16, 20, bottomClearance),
          child: !_hasActiveToken
              ? ResponsiveCenter(
                  maxWidth: 560,
                  applyHorizontalPadding: false,
                  child: GlassCard(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.confirmation_number_outlined,
                          size: 52,
                          color: context.colors.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No Active Queue Token',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: context.colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Join a hospital, temple, restaurant, or civic service queue from the Services tab to track your live counter position here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: context.colors.textSecondary,
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : context.isDesktop
              ? ResponsiveCenter(
                  maxWidth: 1120,
                  applyHorizontalPadding: false,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Column(
                            children: [
                              _buildSmartAlertBanner(),
                              const SizedBox(height: 20),
                              _buildMainTrackingCard(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(child: _buildTimelineCard()),
                    ],
                  ),
                )
              : ResponsiveCenter(
                  maxWidth: 560,
                  applyHorizontalPadding: false,
                  child: Column(
                    children: [
                      _buildSmartAlertBanner(),
                      const SizedBox(height: 24),
                      _buildMainTrackingCard(),
                      const SizedBox(height: 24),
                      _buildTimelineCard(),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildSmartAlertBanner() {
    final (message, icon, color) = _liveAlert;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: context.colors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainTrackingCard() {
    final estMinutes = _peopleAhead * _avgServiceMinutes;
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your Token',
                      style: TextStyle(
                        color: context.colors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _userToken,
                        style: TextStyle(
                          color: widget.isEmergency
                              ? Colors.red
                              : context.colors.primary,
                          fontSize: widget.isEmergency ? 24 : 36,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 1,
                height: 50,
                color: Colors.grey.withOpacity(0.2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Now Serving',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: context.colors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Text(
                          _nowServingToken,
                          key: ValueKey<String>(_nowServingToken),
                          style: TextStyle(
                            color: context.colors.success,
                            fontSize: widget.isEmergency ? 24 : 36,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 36),
          CircularPercentIndicator(
            radius: 100.0,
            lineWidth: 16.0,
            animation: true,
            animateFromLastPercent: true,
            percent: _progress.clamp(0.0, 1.0),
            center: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$_peopleAhead',
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w900,
                    color: context.colors.textPrimary,
                  ),
                ),
                Text(
                  'People Ahead',
                  style: TextStyle(
                    fontSize: 14,
                    color: context.colors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            circularStrokeCap: CircularStrokeCap.round,
            progressColor: widget.isEmergency
                ? Colors.red
                : context.colors.primary,
            backgroundColor: Colors.grey.withOpacity(0.15),
          ),
          const SizedBox(height: 36),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
            decoration: BoxDecoration(
              color: context.colors.background,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: [
                Icon(Icons.timer_outlined, color: context.colors.textSecondary),
                Text(
                  'Est. Wait Time: ',
                  style: TextStyle(
                    color: context.colors.textSecondary,
                    fontSize: 16,
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    '$estMinutes mins',
                    key: ValueKey<int>(estMinutes),
                    style: TextStyle(
                      color: context.colors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!_isDemoFallback && _activeTokenId != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isCancelling ? null : _confirmCancelToken,
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.colors.error,
                  side: BorderSide(
                    color: context.colors.error.withValues(alpha: 0.45),
                  ),
                ),
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text('Leave Queue & Cancel Token'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmCancelToken() async {
    final tokenId = _activeTokenId;
    if (tokenId == null || _isCancelling) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Cancel Token $_userToken?'),
        content: const Text(
          'Leaving this queue will free your spot and decrement the live queue count.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Stay in Queue'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Leave Queue'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isCancelling = true);
    try {
      await _queueRepo.cancelToken(tokenId);
      if (!mounted) return;
      setState(() {
        _hasActiveToken = false;
        _activeTokenId = null;
        _userToken = 'No Active Token';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'You have left the queue and cancelled your token.',
          ),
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

  Widget _buildTimelineCard() {
    final isClose = _peopleAhead <= 3;
    final isNext = _peopleAhead <= 1;
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Queue Movement',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: context.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 24),
          _buildTimelineStep(
            'Token Issued',
            'Token $_userToken confirmed',
            isCompleted: true,
            isFirst: true,
          ),
          _buildTimelineStep(
            'Counter Syncing',
            'Now serving $_nowServingToken',
            isCompleted: true,
          ),
          _buildTimelineStep(
            'In Queue',
            '$_peopleAhead ahead of you',
            isCompleted: true,
            isCurrent: !isClose,
            isPulse: !isClose,
          ),
          _buildTimelineStep(
            'Approaching Counter',
            isClose
                ? 'Prepare your documents'
                : 'Est. ~${_peopleAhead * _avgServiceMinutes} mins',
            isCompleted: isClose,
            isCurrent: isClose && !isNext,
            isPulse: isClose && !isNext,
          ),
          _buildTimelineStep(
            'Your Turn',
            isNext ? 'Proceed to counter!' : 'Waiting for counter',
            isCompleted: isNext,
            isCurrent: isNext,
            isPulse: isNext,
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineStep(
    String title,
    String subtitle, {
    bool isCompleted = false,
    bool isFirst = false,
    bool isLast = false,
    bool isCurrent = false,
    bool isPulse = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            if (!isFirst)
              Container(
                width: 2,
                height: 20,
                color: isCompleted
                    ? context.colors.primary
                    : Colors.grey.withOpacity(0.3),
              ),
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? context.colors.primary
                        : context.colors.cardBackground,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isCompleted
                          ? context.colors.primary
                          : Colors.grey.withOpacity(0.5),
                      width: 3,
                    ),
                    boxShadow: isPulse
                        ? [
                            BoxShadow(
                              color: context.colors.primary.withOpacity(
                                0.6 * _pulseController.value,
                              ),
                              blurRadius: 15,
                              spreadRadius: 5 * _pulseController.value,
                            ),
                          ]
                        : null,
                  ),
                  child: isCompleted && !isCurrent
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : null,
                );
              },
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 30,
                color: isCompleted && !isCurrent
                    ? context.colors.primary
                    : Colors.grey.withOpacity(0.3),
              ),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: isFirst ? 0 : 20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isCurrent
                        ? context.colors.primary
                        : context.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: isCurrent
                        ? context.colors.primary.withOpacity(0.8)
                        : context.colors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
