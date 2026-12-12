import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:smart_queue/repositories/appointment_repository.dart';
import 'package:smart_queue/repositories/booking_repository.dart';
import 'package:smart_queue/repositories/queue_repository.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/widgets/glass_card.dart';
import 'package:smart_queue/services/api_service.dart';

class AnalyticsDashboard extends StatefulWidget {
  const AnalyticsDashboard({super.key});

  @override
  State<AnalyticsDashboard> createState() => _AnalyticsDashboardState();
}

class _AnalyticsDashboardState extends State<AnalyticsDashboard> {
  Map<String, dynamic>? _stats;
  List<double> _weeklyActivity = const [0, 0, 0, 0, 0, 0, 0];
  List<FlSpot> _monthlySpots = const [
    FlSpot(0, 0),
    FlSpot(1, 0),
    FlSpot(2, 0),
    FlSpot(3, 0),
    FlSpot(4, 0),
    FlSpot(5, 0),
  ];
  bool _hasRealData = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchStats();
  }

  Future<void> _fetchStats() async {
    try {
      final results = await Future.wait<dynamic>([
        QueueRepository().watchMyTokens().first,
        AppointmentRepository().watchMyAppointments().first,
        BookingRepository().watchMyBookings().first,
      ]);
      final tokens = results[0] as List<dynamic>;
      final appointments = results[1] as List<dynamic>;
      final bookings = results[2] as List<dynamic>;

      final stats = ApiService.computeDashboardStatsFromLists(
        tokens: tokens,
        appointments: appointments,
        bookings: bookings,
      );

      final countsPerWeekday = List<int>.filled(7, 0);
      final allDates = <DateTime>[
        ...tokens.map((e) => e.createdAt as DateTime),
        ...appointments.map((e) => e.createdAt as DateTime),
        ...bookings.map((e) => e.createdAt as DateTime),
      ];

      for (final dt in allDates) {
        final idx = (dt.weekday - 1).clamp(0, 6);
        countsPerWeekday[idx]++;
      }
      final maxDay = countsPerWeekday.reduce((a, b) => a > b ? a : b);
      final normalizedWeekly = maxDay == 0
          ? const [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
          : countsPerWeekday.map((c) => (c / maxDay).clamp(0.0, 1.0)).toList();

      final now = DateTime.now();
      final monthlyHours = List<double>.filled(6, 0);
      for (final t in tokens) {
        final createdAt = t.createdAt as DateTime;
        final monthDiff =
            (now.year - createdAt.year) * 12 + (now.month - createdAt.month);
        if (monthDiff >= 0 && monthDiff < 6) {
          monthlyHours[5 - monthDiff] +=
              ((t.estimatedWaitMinutes as num?)?.toInt() ?? 0) / 60.0;
        }
      }
      for (final a in appointments) {
        final createdAt = a.createdAt as DateTime;
        final monthDiff =
            (now.year - createdAt.year) * 12 + (now.month - createdAt.month);
        if (monthDiff >= 0 && monthDiff < 6) {
          monthlyHours[5 - monthDiff] += 0.35;
        }
      }

      if (mounted) {
        setState(() {
          _stats = stats;
          _hasRealData = allDates.isNotEmpty;
          _weeklyActivity = normalizedWeekly;
          _monthlySpots = List.generate(
            6,
            (i) => FlSpot(
              i.toDouble(),
              double.parse(monthlyHours[i].toStringAsFixed(2)),
            ),
          );
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _stats ??= const {
            'queues_joined': 0,
            'time_saved': '0m',
            'most_visited': 'None yet',
            'avg_duration': '0m',
            'ai_score': 0,
          };
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: context.colors.background,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final queuesJoined = _stats?['queues_joined']?.toString() ?? '0';
    final timeSaved = _stats?['time_saved']?.toString() ?? '0m';
    final mostVisited = _stats?['most_visited']?.toString() ?? 'Hospitals';
    final avgDuration = _stats?['avg_duration']?.toString() ?? '0m';
    final aiScore = _stats?['ai_score']?.toString() ?? '0';

    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        title: Text(
          'Personal Analytics',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: context.colors.textPrimary,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16, top: 12, bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                FaIcon(
                  FontAwesomeIcons.bolt,
                  color: context.colors.primary,
                  size: 14,
                ),
                SizedBox(width: 6),
                Text(
                  'AI Score: $aiScore',
                  style: TextStyle(
                    color: context.colors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSummaryGrid(
              context,
              queuesJoined,
              timeSaved,
              mostVisited,
              avgDuration,
            ),
            if (!_hasRealData) ...[
              const SizedBox(height: 12),
              Text(
                'No completed queue activity yet — stats update automatically as you join queues and book appointments.',
                style: TextStyle(
                  color: context.colors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
            SizedBox(height: 24),
            _buildTimeSavedChart(context),
            SizedBox(height: 24),
            _buildWeeklyHeatmap(context),
            SizedBox(height: 24),
            _buildEcoImpact(context),
            SizedBox(height: 24),
            _buildAchievements(context),
            SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryGrid(
    BuildContext context,
    String qJoined,
    String tSaved,
    String mVisited,
    String aDuration,
  ) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildInfoCard(
                context,
                'Queues Joined',
                qJoined,
                FontAwesomeIcons.usersLine,
                context.colors.primary,
              ),
            ),
            SizedBox(width: 16),
            Expanded(
              child: _buildInfoCard(
                context,
                'Time Saved',
                tSaved,
                FontAwesomeIcons.clock,
                context.colors.success,
              ),
            ),
          ],
        ),
        SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildInfoCard(
                context,
                'Most Visited',
                mVisited,
                FontAwesomeIcons.hospital,
                context.colors.warning,
              ),
            ),
            SizedBox(width: 16),
            Expanded(
              child: _buildInfoCard(
                context,
                'Avg Duration',
                aDuration,
                FontAwesomeIcons.stopwatch,
                context.colors.error,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildInfoCard(
    BuildContext context,
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          SizedBox(height: 16),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: context.colors.textPrimary,
            ),
          ),
          SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(color: context.colors.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeSavedChart(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Monthly Time Saved (Hours)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              Icon(
                FontAwesomeIcons.chartLine,
                color: context.colors.primary,
                size: 16,
              ),
            ],
          ),
          SizedBox(height: 24),
          SizedBox(
            height: 180,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 5,
                ),
                titlesData: FlTitlesData(
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) {
                        var style = TextStyle(
                          color: context.colors.textSecondary,
                          fontSize: 12,
                        );
                        Widget text;
                        switch (value.toInt()) {
                          case 0:
                            text = Text('Jan', style: style);
                            break;
                          case 1:
                            text = Text('Feb', style: style);
                            break;
                          case 2:
                            text = Text('Mar', style: style);
                            break;
                          case 3:
                            text = Text('Apr', style: style);
                            break;
                          case 4:
                            text = Text('May', style: style);
                            break;
                          case 5:
                            text = Text('Jun', style: style);
                            break;
                          default:
                            text = Text('');
                            break;
                        }
                        return SideTitleWidget(meta: meta, child: text);
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                minX: 0,
                maxX: 5,
                minY: 0,
                maxY: 20,
                lineBarsData: [
                  LineChartBarData(
                    spots: _monthlySpots,
                    isCurved: true,
                    gradient: context.colors.primaryGradient,
                    barWidth: 4,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          context.colors.primary.withValues(alpha: 0.3),
                          context.colors.primary.withValues(alpha: 0.0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyHeatmap(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Weekly Activity Heatmap',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(7, (index) {
              List<String> days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
              List<double> activity = _weeklyActivity;
              return Column(
                children: [
                  Container(
                    width: 30,
                    height: 100,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      heightFactor: activity[index],
                      child: Container(
                        decoration: BoxDecoration(
                          color: activity[index] > 0.7
                              ? context.colors.error
                              : (activity[index] > 0.3
                                    ? context.colors.warning
                                    : context.colors.success),
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    days[index],
                    style: TextStyle(
                      color: context.colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildEcoImpact(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.colors.success.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: FaIcon(
              FontAwesomeIcons.leaf,
              color: context.colors.success,
              size: 28,
            ),
          ),
          SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Eco Impact',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                SizedBox(height: 4),
                Text(
                  '24kg CO₂ Saved',
                  style: TextStyle(
                    color: context.colors.success,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'By avoiding unnecessary travel for wait times.',
                  style: TextStyle(
                    color: context.colors.textSecondary.withValues(alpha: 0.8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAchievements(BuildContext context) {
    final badges = [
      {
        'name': 'Queue Ninja',
        'icon': FontAwesomeIcons.userNinja,
        'color': Colors.purple,
      },
      {
        'name': 'Time Saver',
        'icon': FontAwesomeIcons.hourglassHalf,
        'color': context.colors.primary,
      },
      {
        'name': 'Smart Citizen',
        'icon': FontAwesomeIcons.city,
        'color': Colors.blue,
      },
      {
        'name': 'Healthcare Hero',
        'icon': FontAwesomeIcons.staffSnake,
        'color': context.colors.error,
      },
      {
        'name': 'Temple Express',
        'icon': FontAwesomeIcons.om,
        'color': context.colors.warning,
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Achievement Badges',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        SizedBox(height: 16),
        SizedBox(
          height: 110,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: badges.length,
            itemBuilder: (context, index) {
              final badge = badges[index];
              return Container(
                width: 90,
                margin: const EdgeInsets.only(right: 12),
                child: Column(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: (badge['color'] as Color).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: (badge['color'] as Color).withValues(
                            alpha: 0.3,
                          ),
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: FaIcon(
                          badge['icon'] as IconData,
                          color: badge['color'] as Color,
                          size: 24,
                        ),
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      badge['name'] as String,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
