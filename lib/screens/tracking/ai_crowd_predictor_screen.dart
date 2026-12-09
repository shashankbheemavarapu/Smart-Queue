import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:smart_queue/theme/app_colors.dart';
import 'package:smart_queue/widgets/glass_card.dart';

class AiCrowdPredictorScreen extends StatefulWidget {
  const AiCrowdPredictorScreen({super.key});

  @override
  State<AiCrowdPredictorScreen> createState() => _AiCrowdPredictorScreenState();
}

class _AiCrowdPredictorScreenState extends State<AiCrowdPredictorScreen> {
  int _selectedChipIndex = 0;

  final List<String> _chips = [
    'Best Time',
    'Avoid Now',
    'Fast Service',
    'Low Crowd'
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        title: Text('AI Crowd Predictor', style: TextStyle(fontWeight: FontWeight.bold)),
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
                FaIcon(FontAwesomeIcons.brain, color: context.colors.primary, size: 14),
                SizedBox(width: 6),
                Text('94% Confidence', style: TextStyle(color: context.colors.primary, fontWeight: FontWeight.bold, fontSize: 12)),
              ],
            ),
          )
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSmartChips(),
              SizedBox(height: 24),
              _buildChartCard(),
              SizedBox(height: 24),
              _buildInsightsSection(),
              SizedBox(height: 24),
              _buildHistoricalComparison(),
              SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSmartChips() {
    return SizedBox(
      height: 40,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _chips.length,
        itemBuilder: (context, index) {
          final isSelected = _selectedChipIndex == index;
          return GestureDetector(
            onTap: () => setState(() => _selectedChipIndex = index),
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                gradient: isSelected ? context.colors.primaryGradient : null,
                color: isSelected ? null : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? Colors.transparent : context.colors.primary.withValues(alpha: 0.2),
                ),
                boxShadow: isSelected
                    ? [BoxShadow(color: context.colors.primary.withValues(alpha: 0.3), blurRadius: 8, offset: Offset(0, 4))]
                    : [],
              ),
              child: Text(
                _chips[index],
                style: TextStyle(
                  color: isSelected ? Colors.white : context.colors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildChartCard() {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Waiting Time Trend (Next 6 Hours)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.colors.textPrimary),
          ),
          SizedBox(height: 24),
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: Colors.black.withValues(alpha: 0.05),
                    strokeWidth: 1,
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) {
                        var style = TextStyle(color: context.colors.textSecondary, fontWeight: FontWeight.bold, fontSize: 12);
                        Widget text;
                        switch (value.toInt()) {
                          case 0: text = Text('1 PM', style: style); break;
                          case 2: text = Text('3 PM', style: style); break;
                          case 4: text = Text('5 PM', style: style); break;
                          case 6: text = Text('7 PM', style: style); break;
                          default: text = Text('', style: style); break;
                        }
                        return SideTitleWidget(meta: meta, child: text);
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                      getTitlesWidget: (value, meta) {
                        return SideTitleWidget(
                          meta: meta,
                          child: Text('${value.toInt()}m', style: TextStyle(color: context.colors.textSecondary, fontSize: 12)),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                minX: 0,
                maxX: 6,
                minY: 0,
                maxY: 60,
                lineBarsData: [
                  LineChartBarData(
                    spots: const [
                      FlSpot(0, 15),
                      FlSpot(1, 25),
                      FlSpot(2, 45), // Peak
                      FlSpot(3, 30),
                      FlSpot(4, 20),
                      FlSpot(5, 10),
                      FlSpot(6, 5),
                    ],
                    isCurved: true,
                    gradient: context.colors.primaryGradient,
                    barWidth: 4,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, barData, index) {
                        return FlDotCirclePainter(
                          radius: spot.x == 2 ? 6 : 4,
                          color: spot.x == 2 ? context.colors.error : context.colors.primary,
                          strokeWidth: 2,
                          strokeColor: Colors.white,
                        );
                      },
                    ),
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
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (spot) => Colors.black87,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        return LineTooltipItem(
                          '${spot.y.toInt()} mins',
                          TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        );
                      }).toList();
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightsSection() {
    return Column(
      children: [
        _buildInsightCard(
          icon: FontAwesomeIcons.clock,
          color: context.colors.success,
          title: 'Best Time to Visit',
          subtitle: '7:00 PM today will have the lowest wait time (approx. 5 mins).',
        ),
        SizedBox(height: 16),
        _buildInsightCard(
          icon: FontAwesomeIcons.triangleExclamation,
          color: context.colors.error,
          title: 'Peak Hour Warning',
          subtitle: 'Avoid visiting around 3:00 PM. Expected wait time is over 45 mins.',
        ),
      ],
    );
  }

  Widget _buildInsightCard({required IconData icon, required Color color, required String title, required String subtitle}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
            child: FaIcon(icon, color: color, size: 20),
          ),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16)),
                SizedBox(height: 6),
                Text(subtitle, style: TextStyle(color: context.colors.textPrimary, fontSize: 13, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoricalComparison() {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Historical Crowd Comparison', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.colors.textPrimary)),
          SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Compared to last Tuesday', style: TextStyle(color: context.colors.textSecondary, fontSize: 13)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: context.colors.success.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                child: Text('↓ 12% Less Crowded', style: TextStyle(color: context.colors.success, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: 0.65,
              minHeight: 8,
              backgroundColor: Colors.grey.withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation<Color>(context.colors.primary),
            ),
          ),
          SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Today: Moderate', style: TextStyle(color: context.colors.primary, fontWeight: FontWeight.bold, fontSize: 12)),
              Text('Last Week: High', style: TextStyle(color: context.colors.textSecondary, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}
