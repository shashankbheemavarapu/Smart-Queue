import 'dart:async';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:percent_indicator/percent_indicator.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/widgets/glass_card.dart';

class LiveQueueTrackingScreen extends StatefulWidget {
  final int? hospitalId;
  final String? tokenCode;
  final bool isEmergency;

  const LiveQueueTrackingScreen({
    super.key,
    this.hospitalId,
    this.tokenCode,
    this.isEmergency = false,
  });

  @override
  State<LiveQueueTrackingScreen> createState() => _LiveQueueTrackingScreenState();
}

class _LiveQueueTrackingScreenState extends State<LiveQueueTrackingScreen> with TickerProviderStateMixin {
  late AnimationController _pulseController;
  int _peopleAhead = 12;
  double _progress = 0.65;
  late String _userToken;
  String _alertMessage = "Counter moving faster than expected.";
  IconData _alertIcon = FontAwesomeIcons.bolt;
  Color _alertColor = Colors.green;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _userToken = widget.tokenCode ?? (widget.isEmergency ? "EMERGENCY-E1" : "A-43");
    
    if (widget.isEmergency) {
      _peopleAhead = 1;
      _progress = 0.90;
      _alertMessage = "EMERGENCY PRIORITY PASS ACTIVE: Proceed directly to counter.";
      _alertIcon = FontAwesomeIcons.kitMedical;
      _alertColor = Colors.red;
    }

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _refreshTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_peopleAhead > 1) {
        setState(() {
          _peopleAhead--;
          _progress += 0.05;
          if (_progress > 1.0) _progress = 1.0;

          if (!widget.isEmergency) {
            if (_peopleAhead == 3) {
              _alertMessage = "You are 3 tokens away! Prepare your documents.";
              _alertIcon = FontAwesomeIcons.fileLines;
              _alertColor = context.colors.warning;
            } else if (_peopleAhead == 1) {
              _alertMessage = "You are next! Please proceed to the counter.";
              _alertIcon = FontAwesomeIcons.bullhorn;
              _alertColor = context.colors.error;
            }
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        title: Text('Live Tracking', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              return Transform.scale(
                scale: 1.0 + (_pulseController.value * 0.2),
                child: Container(
                  margin: const EdgeInsets.only(right: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.colors.error.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: context.colors.error.withOpacity(0.5)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: context.colors.error, shape: BoxShape.circle),
                      ),
                      SizedBox(width: 8),
                      Text('LIVE', style: TextStyle(color: context.colors.error, fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                ),
              );
            },
          )
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            children: [
              _buildSmartAlert(),
              SizedBox(height: 24),
              _buildMainTrackingCard(),
              SizedBox(height: 24),
              _buildTimelineCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSmartAlert() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      child: Container(
        key: ValueKey<String>(_alertMessage),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _alertColor.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _alertColor.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            FaIcon(_alertIcon, color: _alertColor, size: 24),
            SizedBox(width: 16),
            Expanded(
              child: Text(
                _alertMessage,
                style: TextStyle(color: _alertColor, fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainTrackingCard() {
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your Token', style: TextStyle(color: context.colors.textSecondary, fontSize: 14)),
                  Text(_userToken, style: TextStyle(color: widget.isEmergency ? Colors.red : context.colors.primary, fontSize: widget.isEmergency ? 24 : 36, fontWeight: FontWeight.w900)),
                ],
              ),
              Container(
                width: 1,
                height: 50,
                color: Colors.grey.withOpacity(0.2),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Now Serving', style: TextStyle(color: context.colors.textSecondary, fontSize: 14)),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Text(
                      'A-${43 - _peopleAhead}',
                      key: ValueKey<int>(_peopleAhead),
                      style: TextStyle(color: context.colors.success, fontSize: 36, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: 40),
          CircularPercentIndicator(
            radius: 100.0,
            lineWidth: 16.0,
            animation: true,
            animateFromLastPercent: true,
            percent: _progress,
            center: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 400),
                  transitionBuilder: (Widget child, Animation<double> animation) {
                    return ScaleTransition(scale: animation, child: child);
                  },
                  child: Text(
                    '$_peopleAhead',
                    key: ValueKey<int>(_peopleAhead),
                    style: TextStyle(fontSize: 48, fontWeight: FontWeight.w900, color: context.colors.textPrimary),
                  ),
                ),
                Text('People Ahead', style: TextStyle(color: context.colors.textSecondary, fontSize: 14)),
              ],
            ),
            circularStrokeCap: CircularStrokeCap.round,
            backgroundColor: Colors.grey.withOpacity(0.1),
            linearGradient: LinearGradient(
              colors: [context.colors.primary, context.colors.secondary],
            ),
          ),
          SizedBox(height: 40),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
            decoration: BoxDecoration(
              color: context.colors.background,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.timer_outlined, color: context.colors.textSecondary),
                SizedBox(width: 8),
                Text(
                  'Est. Wait Time: ',
                  style: TextStyle(color: context.colors.textSecondary, fontSize: 16),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    '${_peopleAhead * 3} mins',
                    key: ValueKey<int>(_peopleAhead),
                    style: TextStyle(color: context.colors.textPrimary, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineCard() {
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Queue Movement', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: context.colors.textPrimary)),
          SizedBox(height: 24),
          _buildTimelineStep('Token Generated', '10:00 AM', isCompleted: true, isFirst: true),
          _buildTimelineStep('Verification Pending', '10:15 AM', isCompleted: true),
          _buildTimelineStep('In Queue (Moving Fast)', 'Live Status', isCompleted: true, isCurrent: true, isPulse: true),
          _buildTimelineStep('Approaching Counter', 'Estimated in ${(_peopleAhead - 3) > 0 ? (_peopleAhead - 3) * 3 : 2} mins', isCompleted: false),
          _buildTimelineStep('Your Turn', 'Be ready!', isCompleted: false, isLast: true),
        ],
      ),
    );
  }

  Widget _buildTimelineStep(String title, String subtitle, {bool isCompleted = false, bool isFirst = false, bool isLast = false, bool isCurrent = false, bool isPulse = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            if (!isFirst)
              Container(
                width: 2,
                height: 20,
                color: isCompleted ? context.colors.primary : Colors.grey.withOpacity(0.3),
              ),
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: isCompleted ? context.colors.primary : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isCompleted ? context.colors.primary : Colors.grey.withOpacity(0.5),
                      width: 3,
                    ),
                    boxShadow: isPulse
                        ? [BoxShadow(color: context.colors.primary.withOpacity(0.6 * _pulseController.value), blurRadius: 15, spreadRadius: 5 * _pulseController.value)]
                        : (isCurrent ? [BoxShadow(color: context.colors.primary.withOpacity(0.3), blurRadius: 8)] : null),
                  ),
                  child: isCompleted && !isCurrent ? Icon(Icons.check, size: 14, color: Colors.white) : null,
                );
              }
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 30,
                color: isCompleted && !isCurrent ? context.colors.primary : Colors.grey.withOpacity(0.3),
              ),
          ],
        ),
        SizedBox(width: 16),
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
                    color: isCurrent ? context.colors.primary : context.colors.textPrimary,
                  ),
                ),
                SizedBox(height: 4),
                Text(subtitle, style: TextStyle(color: isCurrent ? context.colors.primary.withOpacity(0.8) : context.colors.textSecondary, fontSize: 13)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

