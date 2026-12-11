import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../data/iot_models.dart';
import '../../data/sensor_defs.dart';

const _arWeekdays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const _enWeekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _arMonths = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const _enMonths = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December',
];

String _two(int n) => n.toString().padLeft(2, '0');

String _clock(DateTime d, bool ar) {
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final pm = d.hour >= 12;
  return '${_two(h12)}:${_two(d.minute)} ${ar ? (pm ? 'م' : 'ص') : (pm ? 'PM' : 'AM')}';
}

/// Web history `timeLabel` (`toLocale*String` in `en-US` / `ar-EG-u-nu-latn`,
/// i.e. Arabic words with Western digits).
String historyTimeLabel(String raw, String interval, bool ar) {
  if (interval == 'Years' && RegExp(r'^\d{4}$').hasMatch(raw.trim())) return raw.trim();
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  final wd = (ar ? _arWeekdays : _enWeekdays)[d.weekday - 1];
  final mon = (ar ? _arMonths : _enMonths)[d.month - 1];
  switch (interval) {
    case 'Hours':
      return '${ar ? wd : wd.substring(0, 3)} ${_clock(d, ar)}';
    case 'Days':
    case 'Weeks':
      return ar ? '$wd، ${d.day} $mon' : '$wd, ${mon.substring(0, 3)} ${d.day}';
    case 'Months':
      return '$mon ${d.year}';
    case 'Years':
      return '${d.year}';
    default:
      return _clock(d, ar);
  }
}

/// One history area chart (web `AreaChart` per active sensor): series colour
/// gradient 0.6 → 0, auto Y domain, tooltip with 2 decimals, nulls skipped.
class SensorHistoryChart extends StatelessWidget {
  const SensorHistoryChart({super.key, required this.sensor, required this.rows, required this.interval, required this.arabic});

  final SensorDef sensor;
  final List<HistoryRow> rows;
  final String interval;
  final bool arabic;

  @override
  Widget build(BuildContext context) {
    final color = Color(sensorThemeColors[sensor.key] ?? 0xFFC47A2C);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final axisColor = dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final labels = [for (final r in rows) historyTimeLabel(r.timestamp, interval, arabic)];
    final spots = <FlSpot>[
      for (var i = 0; i < rows.length; i++)
        if (rows[i][sensor.historyKey] != null) FlSpot(i.toDouble(), rows[i][sensor.historyKey]!),
    ];
    if (spots.isEmpty) return const SizedBox.shrink();

    var minY = spots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    var maxY = spots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    if (maxY - minY < 1e-9) {
      final pad = maxY.abs() < 1 ? 1.0 : maxY.abs() * 0.1;
      minY -= pad;
      maxY += pad;
    }
    final yInterval = (maxY - minY) / 3;
    final xInterval = rows.length <= 3 ? 1.0 : (rows.length / 3).ceilToDouble();

    return Directionality(
      textDirection: TextDirection.ltr,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: rows.length <= 1 ? 1.0 : (rows.length - 1).toDouble(),
          minY: minY,
          maxY: maxY,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 35,
                interval: yInterval > 0 ? yInterval : 1,
                getTitlesWidget: (v, meta) => Text(
                  v.toStringAsFixed(1),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: axisColor),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: xInterval,
                getTitlesWidget: (v, meta) {
                  final i = v.round();
                  if (i < 0 || i >= labels.length || v != i.toDouble()) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: axisColor),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => dark ? const Color(0xFF1E293B) : const Color(0xFF1B263B),
              getTooltipItems: (touched) => [
                for (final t in touched)
                  LineTooltipItem(
                    '${labels[t.x.round()]}\n',
                    const TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
                    children: [
                      TextSpan(
                        text: t.y.toStringAsFixed(2),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              preventCurveOverShooting: true,
              color: color,
              barWidth: 3,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [color.withValues(alpha: 0.6), color.withValues(alpha: 0)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
