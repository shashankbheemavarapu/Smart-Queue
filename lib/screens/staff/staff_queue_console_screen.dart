import 'package:flutter/material.dart';
import 'package:smart_queue/core/responsive/breakpoints.dart';
import 'package:smart_queue/core/responsive/responsive_layout.dart';
import 'package:smart_queue/models/queue_token_model.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/services/auth_service.dart';
import 'package:smart_queue/theme/app_colors.dart';

/// Trusted Staff Queue Management Console.
/// Access requires admin-assigned Firebase Custom Claim (`staff: true`)
/// or server-only `staff_users/{uid}` authorization enforced by `firestore.rules`.
class StaffQueueConsoleScreen extends StatefulWidget {
  final AuthService? authService;
  final QueueRepository? queueRepository;
  @visibleForTesting
  final Stream<bool>? staffOverrideStream;
  @visibleForTesting
  final Stream<List<QueueDocumentModel>>? queuesOverrideStream;
  @visibleForTesting
  final Stream<List<QueueTokenModel>> Function(String placeId)?
  tokensOverrideBuilder;

  const StaffQueueConsoleScreen({
    super.key,
    this.authService,
    this.queueRepository,
    this.staffOverrideStream,
    this.queuesOverrideStream,
    this.tokensOverrideBuilder,
  });

  @override
  State<StaffQueueConsoleScreen> createState() =>
      _StaffQueueConsoleScreenState();
}

class _StaffQueueConsoleScreenState extends State<StaffQueueConsoleScreen> {
  late final AuthService _authService;
  late final QueueRepository _queueRepo;
  String? _selectedPlaceId;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();
    _queueRepo =
        widget.queueRepository ?? QueueRepository(authService: _authService);
  }

  Future<void> _runStaffAction(
    Future<void> Function() action,
    String okMsg,
  ) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(okMsg), backgroundColor: context.colors.success),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: context.colors.error),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _callNext(QueueDocumentModel queue) async {
    await _runStaffAction(() async {
      final promoted = await _queueRepo.callNextToken(queue.placeId);
      if (promoted == null) {
        throw Exception('No waiting tokens left in ${queue.placeName}.');
      }
    }, 'Now serving next token in ${queue.placeName}.');
  }

  Future<void> _promptSkipOrCancel(QueueTokenModel token, String action) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            action == 'skipped'
                ? 'Skip Token ${token.tokenNumber}'
                : 'Cancel Token ${token.tokenNumber}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Provide a reason to record in the queue audit log:',
                style: TextStyle(color: context.colors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Reason (e.g., No-show after 3 calls)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Back'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                if (reasonCtrl.text.trim().isEmpty) return;
                Navigator.pop(dialogContext, true);
              },
              child: Text(action == 'skipped' ? 'Skip Token' : 'Cancel Token'),
            ),
          ],
        );
      },
    );

    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();

    if (confirmed == true && reason.isNotEmpty) {
      await _runStaffAction(
        () => _queueRepo.skipOrCancelTokenByStaff(
          token.placeId,
          token.tokenId,
          newStatus: action,
          reason: reason,
        ),
        'Token ${token.tokenNumber} marked $action.',
      );
    }
  }

  Color _statusColor(BuildContext context, String status) {
    switch (status.toLowerCase()) {
      case 'serving':
      case 'ready':
      case 'open':
        return context.colors.success;
      case 'waiting':
      case 'preparing':
      case 'paused':
        return context.colors.warning;
      case 'completed':
      case 'served':
        return context.colors.primary;
      case 'cancelled':
      case 'skipped':
      case 'closed':
        return context.colors.error;
      default:
        return context.colors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(
          'Staff Queue Console',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: colors.cardBackground,
        elevation: 0,
        iconTheme: IconThemeData(color: colors.textPrimary),
      ),
      body: StreamBuilder<bool>(
        stream: widget.staffOverrideStream ?? _authService.watchIsStaff(),
        builder: (context, authSnap) {
          if (authSnap.connectionState == ConnectionState.waiting &&
              !authSnap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (authSnap.data != true) {
            return Center(
              child: ResponsiveCenter.form(
                maxWidth: 480,
                child: Card(
                  color: colors.cardBackground,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lock_person_rounded,
                          size: 56,
                          color: colors.error,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Staff Authorization Required',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Only administrator-verified staff accounts can call tokens, complete queues, or update service status.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          return StreamBuilder<List<QueueDocumentModel>>(
            stream:
                widget.queuesOverrideStream ??
                _queueRepo.watchAllQueues(limit: 50),
            builder: (context, queueSnap) {
              if (queueSnap.connectionState == ConnectionState.waiting &&
                  !queueSnap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (queueSnap.hasError) {
                return Center(
                  child: Text(
                    'Failed to load active queues: ${queueSnap.error}',
                    style: TextStyle(color: colors.error),
                  ),
                );
              }
              final queues = queueSnap.data ?? const [];
              if (queues.isEmpty) {
                return Center(
                  child: Text(
                    'No active queues found in Firestore yet.',
                    style: TextStyle(color: colors.textSecondary),
                  ),
                );
              }

              final selected = queues.firstWhere(
                (q) => q.placeId == _selectedPlaceId,
                orElse: () => queues.first,
              );

              final isDesktop = context.isDesktop;

              return DesktopScrollbar(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: ResponsiveCenter(
                    maxWidth: 1200,
                    child: isDesktop
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 340,
                                child: _buildQueueList(queues, selected),
                              ),
                              const SizedBox(width: 24),
                              Expanded(
                                child: _buildSelectedQueuePanel(selected),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildQueueList(queues, selected),
                              const SizedBox(height: 20),
                              _buildSelectedQueuePanel(selected),
                            ],
                          ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildQueueList(
    List<QueueDocumentModel> queues,
    QueueDocumentModel selected,
  ) {
    final colors = context.colors;
    return Card(
      color: colors.cardBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Active Queues (${queues.length})',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            ...queues.map((q) {
              final isSelected = q.placeId == selected.placeId;
              final statusColor = _statusColor(context, q.queueStatus);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? colors.primary.withValues(alpha: 0.1)
                      : colors.background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? colors.primary
                        : Theme.of(context).dividerColor,
                  ),
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  child: ListTile(
                    title: Text(
                      q.placeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      'Serving ${q.nowServingToken} • ${q.waitingCount} waiting',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: Chip(
                      label: Text(
                        q.queueStatus.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                      backgroundColor: statusColor.withValues(alpha: 0.12),
                      side: BorderSide.none,
                    ),
                    onTap: () => setState(() => _selectedPlaceId = q.placeId),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedQueuePanel(QueueDocumentModel queue) {
    final colors = context.colors;
    final isDining =
        queue.category.toLowerCase().contains('restaurant') ||
        queue.category.toLowerCase().contains('dining');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          queue.placeName,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${queue.category} • Avg ${queue.avgServiceMinutes} min/token',
                          style: TextStyle(color: colors.textSecondary),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: _isBusy ? null : () => _callNext(queue),
                      icon: const Icon(Icons.campaign_rounded),
                      label: const Text('Call Next'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _metricTile(
                      'Now Serving',
                      queue.nowServingToken,
                      colors.success,
                    ),
                    _metricTile(
                      'Waiting',
                      '${queue.waitingCount}',
                      colors.warning,
                    ),
                    _metricTile(
                      'Last Issued',
                      '${queue.lastIssuedNumber}',
                      colors.primary,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Queue Status',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['open', 'paused', 'closed'].map((state) {
                    final active = queue.queueStatus == state;
                    return ChoiceChip(
                      label: Text(state.toUpperCase()),
                      selected: active,
                      onSelected: _isBusy
                          ? null
                          : (_) => _runStaffAction(
                              () => _queueRepo.updateQueueControl(
                                queue.placeId,
                                queueStatus: state,
                              ),
                              'Queue status updated to ${state.toUpperCase()}.',
                            ),
                    );
                  }).toList(),
                ),
                if (isDining) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Kitchen Progression',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ['idle', 'preparing', 'ready', 'served'].map((
                      stage,
                    ) {
                      final active = queue.kitchenStatus == stage;
                      return ChoiceChip(
                        label: Text(stage.toUpperCase()),
                        selected: active,
                        onSelected: _isBusy
                            ? null
                            : (_) => _runStaffAction(
                                () => _queueRepo.updateQueueControl(
                                  queue.placeId,
                                  kitchenStatus: stage,
                                ),
                                'Kitchen stage set to ${stage.toUpperCase()}.',
                              ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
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
                Text(
                  'Queue Tokens',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                StreamBuilder<List<QueueTokenModel>>(
                  stream: widget.tokensOverrideBuilder != null
                      ? widget.tokensOverrideBuilder!(queue.placeId)
                      : _queueRepo.watchQueueTokens(queue.placeId),
                  builder: (context, tokSnap) {
                    if (tokSnap.connectionState == ConnectionState.waiting &&
                        !tokSnap.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final tokens = tokSnap.data ?? const [];
                    if (tokens.isEmpty) {
                      return Text(
                        'No tokens issued for this queue yet.',
                        style: TextStyle(color: colors.textSecondary),
                      );
                    }
                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: tokens.length,
                      separatorBuilder: (_, _) => const Divider(height: 16),
                      itemBuilder: (context, index) {
                        final t = tokens[index];
                        final badgeColor = _statusColor(context, t.status);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: badgeColor.withValues(
                                    alpha: 0.14,
                                  ),
                                  child: Text(
                                    t.tokenNumber,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: badgeColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${t.tokenNumber} • ${t.patientName}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        '${t.queueType} • Status: ${t.status.toUpperCase()}'
                                        '${t.kitchenStatus != null ? ' • Kitchen: ${t.kitchenStatus}' : ''}'
                                        '${t.cancelReason != null && t.cancelReason!.isNotEmpty ? ' • ${t.cancelReason}' : ''}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (t.isActive) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _isBusy
                                        ? null
                                        : () => _runStaffAction(
                                            () => _queueRepo.completeToken(
                                              queue.placeId,
                                              t.tokenId,
                                            ),
                                            'Token ${t.tokenNumber} completed.',
                                          ),
                                    icon: const Icon(
                                      Icons.check_circle_outline,
                                      size: 16,
                                    ),
                                    label: const Text('Complete'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _isBusy
                                        ? null
                                        : () =>
                                              _promptSkipOrCancel(t, 'skipped'),
                                    icon: const Icon(
                                      Icons.skip_next_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('Skip'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _isBusy
                                        ? null
                                        : () => _promptSkipOrCancel(
                                            t,
                                            'cancelled',
                                          ),
                                    icon: const Icon(
                                      Icons.cancel_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('Cancel'),
                                  ),
                                  if (isDining)
                                    OutlinedButton.icon(
                                      onPressed: _isBusy
                                          ? null
                                          : () => _runStaffAction(
                                              () => _queueRepo
                                                  .updateTokenKitchenStatus(
                                                    t.tokenId,
                                                    t.kitchenStatus ==
                                                            'preparing'
                                                        ? 'ready'
                                                        : 'preparing',
                                                  ),
                                              'Updated kitchen status for ${t.tokenNumber}.',
                                            ),
                                      icon: const Icon(
                                        Icons.restaurant_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        t.kitchenStatus == 'preparing'
                                            ? 'Mark Food Ready'
                                            : 'Mark Preparing',
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _metricTile(String label, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: context.colors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
