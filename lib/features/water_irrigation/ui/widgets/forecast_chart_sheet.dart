import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../../../core/config/app_colors.dart';
import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';
import '../../data/water_models.dart';

/// "Smart Irrigation Forecast Details" modal of the web view: water per faddan
/// as bars (left axis) with AI score, wind and ETo lines (right axis).
Future<void> showForecastChartSheet(BuildContext context, List<ForecastDayResult> results, String? bestDate) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.92,
      child: _ForecastChartBody(results: results, bestDate: bestDate),
    ),
  );
}

class _ForecastChartBody extends StatelessWidget {
  const _ForecastChartBody({required this.results, required this.bestDate});

  final List<ForecastDayResult> results;
  final String? bestDate;

  static const double _leftReserved = 44;
  static const double _rightReserved = 36;
  static const double _bottomReserved = 30;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final isAr = context.isArabic;
    final fmt = NumberFormat('#,##0', 'en_US');

    final waterName = context.l('Water (L/Fad)', 'المياه (لتر/فدان)');
    final scoreName = context.l('AI Score (out of 100)', 'تقييم الذكاء الاصطناعي (من 100)');
    final windName = context.l('Wind Speed (km/h)', 'سرعة الرياح (كم/س)');
    final etoName = context.l('ETo (mm/day)', 'البخر اليومي (مم)');

    const windColor = AppColors.danger;
    const etoColor = AppColors.warning;
    final waterColor = AppColors.info;
    final bestColor = Colors.lightBlue;
    final scoreColor = p.leaf;

    final water = results.map((r) => r.result.litersPerFaddan.toDouble()).toList();
    final score = results.map((r) => r.score.roundToDouble()).toList();
    final wind = results.map((r) => r.windSpeed).toList();
    final eto = results.map((r) => r.result.etoMmDay).toList();
    String dateLabel(String d) {
      final s = d.length > 5 ? d.substring(5) : d;
      return d.isEmpty ? '' : (isAr ? 'يوم $s' : s);
    }

    final maxWater = water.isEmpty ? 1.0 : water.reduce(math.max);
    final rightVals = [...score, ...wind, ...eto];
    final rightMax = rightVals.isEmpty ? 100.0 : rightVals.reduce(math.max);
    final rightMin = rightVals.isEmpty ? 0.0 : math.min(0.0, rightVals.reduce(math.min));
    final topLeft = (maxWater <= 0 ? 1.0 : maxWater) * 1.15;
    final topRight = (rightMax <= 0 ? 1.0 : rightMax) * 1.15;

    final axisStyle = TextStyle(fontSize: 11, color: scheme.onSurfaceVariant);
    String kFmt(double v) => v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : jsNum(v.round());
    final grid = FlGridData(
      drawVerticalLine: false,
      getDrawingHorizontalLine: (_) => FlLine(color: scheme.outlineVariant.withValues(alpha: 0.6), strokeWidth: 1, dashArray: [3, 3]),
    );
    final n = results.length;

    Widget legendDot(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: const TextStyle(fontSize: 12))),
        ]);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.accent.withValues(alpha: 0.3)),
            ),
            child: Icon(Icons.bar_chart, color: p.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.l('Smart Irrigation Forecast Details', 'تفاصيل التوقعات الذكية للري'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                context.l(
                  'Every day starts with 100 points. Deductions for high wind/water needs, bonuses for rain. Highest score is most efficient.',
                  'يبدأ كل يوم برصيد 100 نقطة. يُخصم منه عند اشتداد الرياح (تشتت الرشاشات وتزيد البخر) أو زيادة كميات المياه المطلوبة، ويُضاف بونص للأيام الممطرة. اليوم الحاصل على أعلى نقاط خضراء هو الأوفر والأكفأ للري.',
                ),
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Text(
          context.l('Left Axis: Water (L/Fad) | Right Axis: Weather & AI Score',
              'المحور الأيسر: احتياج المياه (لتر/فدان) | المحور الأيمن: مؤشرات الطقس وتقييم الـ AI'),
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 14, runSpacing: 6, children: [
          legendDot(AppColors.success, '80 - 100: ${context.l('Ideal', 'يوم مثالي للري')}'),
          legendDot(AppColors.warning, '50 - 79: ${context.l('Acceptable', 'مقبول (راقب الرياح)')}'),
          legendDot(AppColors.danger, context.l('Not suitable', 'أقل من 50: غير مناسب')),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 14, runSpacing: 6, children: [
          legendDot(waterColor, waterName),
          legendDot(scoreColor, scoreName),
          legendDot(windColor, windName),
          legendDot(etoColor, etoName),
        ]),
        const SizedBox(height: 12),
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            height: 400,
            child: Stack(children: [
              // Water bars, left axis
              BarChart(BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: topLeft,
                minY: 0,
                gridData: grid,
                borderData: FlBorderData(show: false),
                barTouchData: BarTouchData(enabled: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _leftReserved,
                      getTitlesWidget: (v, meta) => Text(kFmt(v), style: axisStyle.copyWith(color: waterColor)),
                    ),
                  ),
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _rightReserved,
                      getTitlesWidget: (_, _) => const SizedBox.shrink(),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _bottomReserved,
                      getTitlesWidget: (v, meta) {
                        final i = v.toInt();
                        if (i < 0 || i >= n) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(dateLabel(results[i].date), style: axisStyle),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < n; i++)
                    BarChartGroupData(x: i, barRods: [
                      BarChartRodData(
                        toY: water[i],
                        width: 30,
                        color: results[i].date == bestDate ? bestColor : waterColor,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ]),
                ],
              )),
              // Score / wind / ETo lines, right axis
              LineChart(LineChartData(
                minX: -0.5,
                maxX: n - 0.5,
                minY: rightMin,
                maxY: topRight,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _leftReserved,
                      getTitlesWidget: (_, _) => const SizedBox.shrink(),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _bottomReserved,
                      getTitlesWidget: (_, _) => const SizedBox.shrink(),
                    ),
                  ),
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _rightReserved,
                      getTitlesWidget: (v, meta) => Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(jsNum(v.round()), style: axisStyle.copyWith(color: AppColors.success)),
                      ),
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => scheme.inverseSurface,
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItems: (spots) {
                      return [
                        for (var k = 0; k < spots.length; k++)
                          if (k == 0)
                            LineTooltipItem(
                              '${dateLabel(results[spots[k].x.toInt()].date)}\n',
                              TextStyle(color: scheme.onInverseSurface, fontSize: 12, fontWeight: FontWeight.w600),
                              children: [
                                TextSpan(
                                  text: '$waterName: ${fmt.format(water[spots[k].x.toInt()])} ${context.l('L/Faddan', 'لتر/فدان')}\n',
                                  style: TextStyle(color: waterColor, fontSize: 12),
                                ),
                                TextSpan(
                                  text: '$scoreName: ${jsNum(score[spots[k].x.toInt()])} ${context.l('pts', 'نقطة')}\n',
                                  style: TextStyle(color: scoreColor, fontSize: 12),
                                ),
                                TextSpan(
                                  text: '$windName: ${jsNum(wind[spots[k].x.toInt()])} ${context.l('km/h', 'كم/س')}\n',
                                  style: const TextStyle(color: windColor, fontSize: 12),
                                ),
                                TextSpan(
                                  text: '$etoName: ${jsNum(eto[spots[k].x.toInt()])} ${context.l('mm', 'مم')}',
                                  style: const TextStyle(color: etoColor, fontSize: 12),
                                ),
                              ],
                            )
                          else
                            null,
                      ];
                    },
                  ),
                ),
                lineBarsData: [
                  _line(score, scoreColor, 3.5, 6),
                  _line(wind, windColor, 2, 4, dash: const [4, 4]),
                  _line(eto, etoColor, 2, 4),
                ],
              )),
            ]),
          ),
        ),
      ],
    );
  }

  LineChartBarData _line(List<double> values, Color color, double width, double dot, {List<int>? dash}) {
    return LineChartBarData(
      spots: [for (var i = 0; i < values.length; i++) FlSpot(i.toDouble(), values[i])],
      isCurved: true,
      preventCurveOverShooting: true,
      color: color,
      barWidth: width,
      dashArray: dash,
      dotData: FlDotData(
        getDotPainter: (_, _, _, _) => FlDotCirclePainter(radius: dot, color: color, strokeWidth: 0),
      ),
    );
  }
}
