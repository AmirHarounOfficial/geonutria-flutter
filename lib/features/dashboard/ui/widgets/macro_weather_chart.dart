import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/localization/web_t.dart';
import '../../data/iot_models.dart';
import '../../data/iot_repository.dart';

enum _SeriesType { line, bar, area }

class _WeatherVar {
  const _WeatherVar(this.key, this.labelPath, this.unitKey, this.unit, this.color, this.icon, this.type);
  final String key;
  final String labelPath;
  final String unitKey;
  final String unit;
  final Color color;
  final IconData icon;
  final _SeriesType type;
}

const _vars = [
  _WeatherVar('temperature_c', 'iot.ambientTemp', 'celsius', '°C', Color(0xFFF97316), Icons.thermostat, _SeriesType.line),
  _WeatherVar('relative_humidity', 'dashboard.hum', 'percent', '%', Color(0xFF06B6D4), Icons.water_drop_outlined, _SeriesType.line),
  _WeatherVar('precipitation_mm', 'iot.rainfall', 'mm', 'mm', Color(0xFF3B82F6), Icons.grain, _SeriesType.bar),
  _WeatherVar('cloud_cover_pct', 'iot.cloudCover', 'percent', '%', Color(0xFF94A3B8), Icons.cloud_outlined, _SeriesType.area),
  _WeatherVar('wind_speed_kmh', 'iot.windSpeed', 'km_h', 'km/h', Color(0xFF10B981), Icons.air, _SeriesType.line),
  _WeatherVar('solar_radiation_wm2', 'iot.solarRad', 'W_m2', 'W/m²', Color(0xFFF59E0B), Icons.wb_sunny_outlined, _SeriesType.area),
];

const _intervals = ['Days', 'Weeks', 'Months'];

const _arMonths = {
  'Jan': 'يناير', 'Feb': 'فبراير', 'Mar': 'مارس', 'Apr': 'أبريل', 'May': 'مايو', 'Jun': 'يونيو',
  'Jul': 'يوليو', 'Aug': 'أغسطس', 'Sep': 'سبتمبر', 'Oct': 'أكتوبر', 'Nov': 'نوفمبر', 'Dec': 'ديسمبر',
};

/// Server labels ("Today", "Nov 06", "W/C Nov 06", "Nov 2026") in Arabic.
String arabicWeatherLabel(String s) {
  if (s == 'Today') return 'اليوم';
  final m = RegExp(r'^(W/C )?([A-Z][a-z]{2}) (\d{1,4})$').firstMatch(s);
  if (m == null || !_arMonths.containsKey(m[2])) return s;
  if (m[3]!.length == 4) return '${_arMonths[m[2]]} ${m[3]}';
  return '${m[1] != null ? 'أسبوع ' : ''}${int.parse(m[3]!)} ${_arMonths[m[2]]}';
}

/// Port of web `components/MacroWeatherChart.js`.
class MacroWeatherChart extends StatefulWidget {
  const MacroWeatherChart({super.key, required this.deviceId, required this.repo, this.onLoaded});

  final int? deviceId;
  final IotRepository repo;

  /// Called after each successful load (the dashboard re-commits its weather
  /// report block, which the chart response would otherwise replace).
  final VoidCallback? onLoaded;

  @override
  State<MacroWeatherChart> createState() => _MacroWeatherChartState();
}

class _MacroWeatherChartState extends State<MacroWeatherChart> {
  String _interval = 'Days';
  List<WeatherPoint> _data = const [];
  bool _loading = false;
  String? _error;
  final Set<String> _active = {for (final v in _vars) v.key};
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(covariant MacroWeatherChart old) {
    super.didUpdateWidget(old);
    if (old.deviceId != widget.deviceId) _fetch();
  }

  Future<void> _fetch() async {
    final id = widget.deviceId;
    if (id == null) return;
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.repo.getWeatherCharts(id, interval: _interval);
      if (!mounted || gen != _gen) return;
      setState(() {
        if (res != null) {
          _data = res;
        } else {
          _error = 'No data returned from server.';
        }
      });
      if (res != null) widget.onLoaded?.call();
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() => _error = 'Failed to fetch weather data.');
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  void _toggle(String key) {
    setState(() {
      if (_active.contains(key)) {
        if (_active.length > 1) _active.remove(key);
      } else {
        _active.add(key);
      }
    });
  }

  String _unit(BuildContext context, _WeatherVar v) {
    final u = context.wt('common.units.${v.unitKey}');
    return u == v.unitKey ? v.unit : u;
  }

  String _label(BuildContext context, _WeatherVar v) => '${context.wt(v.labelPath)} (${_unit(context, v)})';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? Colors.grey.shade400 : Colors.grey.shade600;
    final indigo = dark ? const Color(0xFF818CF8) : const Color(0xFF6366F1);
    final hasData = _data.any(
      (d) => d.values['temperature_c'] != null || d.values['relative_humidity'] != null || d.values['wind_speed_kmh'] != null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            const Icon(Icons.wb_sunny_outlined, color: Color(0xFFF59E0B), size: 20),
            Text(context.wt('iot.macroChartTitle'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text(context.wt('iot.macroChartSub'), style: TextStyle(fontSize: 12, color: muted)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    for (final iv in _intervals)
                      Expanded(
                        child: Semantics(
                          selected: _interval == iv,
                          button: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              if (_interval == iv) return;
                              setState(() => _interval = iv);
                              _fetch();
                            },
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 40),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _interval == iv ? const Color(0xFFF59E0B) : null,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                context.wt('iot.${iv.toLowerCase()}'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _interval == iv ? const Color(0xFF0F172A) : muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 48,
              height: 48,
              child: IconButton.outlined(
                tooltip: 'Refresh',
                onPressed: _loading ? null : _fetch,
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 3.6,
          children: [
            for (final v in _vars)
              Semantics(
                selected: _active.contains(v.key),
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _toggle(v.key),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _active.contains(v.key) ? v.color : scheme.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _active.contains(v.key) ? v.color : scheme.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Icon(v.icon, size: 14, color: _active.contains(v.key) ? const Color(0xFF0F172A) : muted),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            context.wt(v.labelPath),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _active.contains(v.key) ? const Color(0xFF0F172A) : muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 28, height: 2, color: Colors.grey),
                const SizedBox(width: 6),
                Text(context.wt('iot.historical'), style: TextStyle(fontSize: 12, color: muted)),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 28, height: 2, color: const Color(0x99818CF8)),
                const SizedBox(width: 6),
                Text(
                  context.wt('iot.shadedForecast'),
                  style: TextStyle(fontSize: 12, color: indigo, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 4),
                Icon(Icons.trending_up, size: 12, color: indigo),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
          ),
          child: Column(
            children: [
              if (widget.deviceId == null)
                SizedBox(
                  height: 240,
                  child: Center(child: Text(context.wt('iot.selectDeviceChart'), style: TextStyle(color: muted))),
                )
              else if (_loading)
                SizedBox(
                  height: 240,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 36,
                        height: 36,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF59E0B)),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        context.wt('iot.fetchingWeather'),
                        style: TextStyle(color: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309)),
                      ),
                    ],
                  ),
                )
              else if (_error != null)
                SizedBox(
                  height: 240,
                  child: Center(child: Text(_error!, style: const TextStyle(color: Color(0xFFDC2626)))),
                )
              else if (!hasData)
                SizedBox(
                  height: 240,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.cloud_outlined, size: 40, color: Colors.grey),
                      const SizedBox(height: 8),
                      Text(context.wt('iot.noWeatherYet'), style: TextStyle(color: muted, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 4),
                      Text(
                        context.wt('iot.noWeatherDesc'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                )
              else
                SizedBox(height: 300, child: _chart(context, dark, indigo)),
              if (hasData && !_loading)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    context.wt('iot.weatherFooter'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, color: muted),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chart(BuildContext context, bool dark, Color indigo) {
    final ar = context.isArabic;
    String fmt(String l) => ar ? arabicWeatherLabel(l) : l;
    final axis = dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final n = _data.length;
    final active = [for (final v in _vars) if (_active.contains(v.key)) v];

    // Single shared Y axis, like the web ComposedChart.
    final allVals = <double>[
      for (final v in active)
        for (final d in _data)
          if (d.values[v.key] != null) d.values[v.key]!,
    ];
    var minY = allVals.isEmpty ? 0.0 : allVals.reduce((a, b) => a < b ? a : b);
    var maxY = allVals.isEmpty ? 1.0 : allVals.reduce((a, b) => a > b ? a : b);
    if (minY > 0) minY = 0;
    if (maxY - minY < 1e-9) maxY = minY + 1;
    maxY += (maxY - minY) * 0.05;

    final firstFc = _data.indexWhere((d) => d.isForecast);
    final nowIdx = _data.lastIndexWhere((d) => !d.isForecast);
    const barHalf = 0.3;

    final bars = <LineChartBarData>[];
    for (final v in active) {
      if (v.type == _SeriesType.bar) {
        // Bars drawn as filled rectangles along the zero line.
        final spots = <FlSpot>[];
        for (var i = 0; i < n; i++) {
          final y = _data[i].values[v.key];
          if (y == null) continue;
          spots
            ..add(FlSpot(i - barHalf, 0))
            ..add(FlSpot(i - barHalf, y))
            ..add(FlSpot(i + barHalf, y))
            ..add(FlSpot(i + barHalf, 0));
        }
        if (spots.isEmpty) continue;
        bars.add(LineChartBarData(
          spots: spots,
          barWidth: 0,
          color: v.color.withValues(alpha: 0.75),
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(show: true, color: v.color.withValues(alpha: 0.75)),
        ));
        continue;
      }
      final spots = [
        for (var i = 0; i < n; i++)
          if (_data[i].values[v.key] != null) FlSpot(i.toDouble(), _data[i].values[v.key]!),
      ];
      if (spots.isEmpty) continue;
      bars.add(LineChartBarData(
        spots: spots,
        isCurved: true,
        preventCurveOverShooting: true,
        color: v.color,
        barWidth: 2,
        dotData: const FlDotData(show: false),
        belowBarData: v.type == _SeriesType.area
            ? BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [v.color.withValues(alpha: 0.35), v.color.withValues(alpha: 0.02)],
                ),
              )
            : BarAreaData(show: false),
      ));
    }

    final xInterval = n <= 6 ? 1.0 : (n / 5).ceilToDouble();

    return Directionality(
      textDirection: TextDirection.ltr,
      child: LineChart(
        LineChartData(
          minX: -0.5,
          maxX: n - 0.5,
          minY: minY,
          maxY: maxY,
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: dark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
              strokeWidth: 1,
              dashArray: [3, 3],
            ),
          ),
          borderData: FlBorderData(show: false),
          rangeAnnotations: RangeAnnotations(
            verticalRangeAnnotations: [
              if (firstFc >= 0 && n > 0)
                VerticalRangeAnnotation(
                  x1: firstFc.toDouble(),
                  x2: (n - 1).toDouble(),
                  color: dark ? const Color(0x206366F1) : const Color(0x106366F1),
                ),
            ],
          ),
          extraLinesData: ExtraLinesData(
            verticalLines: [
              if (nowIdx >= 0)
                VerticalLine(
                  x: nowIdx.toDouble(),
                  color: indigo,
                  strokeWidth: 1.5,
                  dashArray: [6, 3],
                  label: VerticalLineLabel(
                    show: true,
                    alignment: Alignment.topRight,
                    style: TextStyle(fontSize: 10, color: indigo, fontWeight: FontWeight.w700),
                    labelResolver: (_) => context.wt('iot.nowLabel'),
                  ),
                ),
            ],
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 36,
                getTitlesWidget: (v, meta) {
                  if (v == meta.max || (v == meta.min && v != 0)) return const SizedBox.shrink();
                  return Text(
                    v.abs() >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : v.toStringAsFixed(v.abs() < 10 ? 1 : 0),
                    style: TextStyle(fontSize: 11, color: axis),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: xInterval,
                getTitlesWidget: (v, meta) {
                  final i = v.round();
                  if (v != i.toDouble() || i < 0 || i >= n) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(fmt(_data[i].label), style: TextStyle(fontSize: 11, color: axis)),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              maxContentWidth: 220,
              getTooltipColor: (_) => dark ? const Color(0xFF0F172A) : Colors.white,
              tooltipBorder: BorderSide(color: dark ? const Color(0xFF334155) : const Color(0xFFE5E7EB)),
              getTooltipItems: (touched) {
                if (touched.isEmpty) return const [];
                final i = touched.first.x.round().clamp(0, n - 1);
                final p = _data[i];
                final textColor = dark ? Colors.white : const Color(0xFF1B263B);
                final children = <TextSpan>[
                  if (p.isForecast) TextSpan(text: '  ${context.wt('iot.forecast')}', style: TextStyle(color: indigo, fontSize: 9)),
                  for (final v in active)
                    if (p.values[v.key] != null)
                      TextSpan(
                        text: '\n${_label(context, v)}: ${formatValue(p.values[v.key]!)} ${_unit(context, v)}',
                        style: TextStyle(color: v.color, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                  TextSpan(
                    text: '\n${_sourceText(ar, p)}',
                    style: TextStyle(color: textColor.withValues(alpha: 0.6), fontSize: 9),
                  ),
                ];
                return [
                  for (var k = 0; k < touched.length; k++)
                    k == 0
                        ? LineTooltipItem(
                            fmt(p.label),
                            TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 12),
                            textAlign: TextAlign.start,
                            children: children,
                          )
                        : null,
                ];
              },
            ),
          ),
          lineBarsData: bars,
        ),
      ),
    );
  }

  static String formatValue(double v) => v == v.roundToDouble() ? v.toInt().toString() : '${double.parse(v.toStringAsFixed(2))}';

  static String _sourceText(bool ar, WeatherPoint p) {
    if (ar) {
      return p.source == 'db'
          ? 'المصدر: قراءات الحساس'
          : p.source == 'api'
          ? (p.isForecast ? 'المصدر: توقعات Open-Meteo' : 'المصدر: سجل Open-Meteo')
          : 'لا توجد بيانات';
    }
    return p.source == 'db'
        ? 'Source: DB Historical'
        : p.source == 'api'
        ? (p.isForecast ? 'Source: Open-Meteo Forecast' : 'Source: Open-Meteo Historical')
        : 'No data';
  }
}
