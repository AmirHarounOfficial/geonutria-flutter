import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';
import '../../../../core/validation/validation_rules.dart';
import '../../bloc/iot_cubit.dart' show formatNum;
import '../../data/sensor_defs.dart';
import 'gauge_chart.dart';

/// Icon of each sensor (web lucide icons).
IconData sensorIcon(String key) => switch (key) {
  'Soil_Moisture' || 'TDS' => Icons.water_drop_outlined,
  'Ambient_Temperature' || 'Soil_Temperature' => Icons.thermostat,
  'Humidity' => Icons.air,
  'Soil_pH' => Icons.science_outlined,
  'Nitrogen_Level' || 'Phosphorus_Level' || 'Potassium_Level' => Icons.eco_outlined,
  'Electrochemical_Signal' || 'Salinity' => Icons.waves,
  _ => Icons.monitor_heart_outlined,
};

/// Localised label / unit of a sensor (`t.dashboard.*`, `t.common.units.*`).
String sensorLabel(BuildContext context, SensorDef s) => context.wt('dashboard.${s.labelKey}');

String sensorUnit(BuildContext context, SensorDef s) {
  if (s.unitKey.isEmpty) return '';
  final v = context.wt('common.units.${s.unitKey}');
  return v == s.unitKey ? s.unitFallback : v;
}

/// Bright status colour and the darker text shade used on light cards.
(Color, Color) toneColors(BuildContext context, ValueTone tone) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (tone) {
    ValueTone.green => (const Color(0xFF10B981), dark ? const Color(0xFF34D399) : const Color(0xFF047857)),
    ValueTone.yellow => (const Color(0xFFEAB308), dark ? const Color(0xFFFACC15) : const Color(0xFFA16207)),
    ValueTone.red => (const Color(0xFFEF4444), dark ? const Color(0xFFF87171) : const Color(0xFFB91C1C)),
    ValueTone.grey => (const Color(0xFF94A3B8), dark ? const Color(0xFF94A3B8) : const Color(0xFF475569)),
  };
}

/// Port of web `components/ui/SensorCard.js`.
class SensorCard extends StatefulWidget {
  const SensorCard({
    super.key,
    required this.sensor,
    required this.manual,
    required this.displayVal,
    this.manualInput = '',
    this.isLive = false,
    this.onManualChange,
  });

  final SensorDef sensor;
  final bool manual;

  /// Value used for the status colour (and the live gauge).
  final double? displayVal;

  /// Raw manual text ('' while retyping).
  final String manualInput;
  final bool isLive;
  final ValueChanged<String>? onManualChange;

  @override
  State<SensorCard> createState() => _SensorCardState();
}

class _SensorCardState extends State<SensorCard> with SingleTickerProviderStateMixin {
  late final TextEditingController _ctrl = TextEditingController(text: widget.manualInput);
  final _focus = FocusNode();
  late final AnimationController _ping = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      setState(() {});
      if (!_focus.hasFocus && widget.manualInput.isEmpty) widget.onManualChange?.call('0');
    });
    _syncPing();
  }

  @override
  void didUpdateWidget(covariant SensorCard old) {
    super.didUpdateWidget(old);
    if (widget.manualInput != _ctrl.text) {
      _ctrl.value = TextEditingValue(
        text: widget.manualInput,
        selection: TextSelection.collapsed(offset: widget.manualInput.length),
      );
    }
    _syncPing();
  }

  void _syncPing() {
    final on = widget.isLive && widget.sensor.key == 'Soil_Moisture' && !widget.manual;
    if (on && !_ping.isAnimating) {
      _ping.repeat();
    } else if (!on && _ping.isAnimating) {
      _ping.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    _ping.dispose();
    super.dispose();
  }

  double get _numericVal {
    final v = widget.manualInput.trim();
    if (v.isEmpty) return 0;
    return double.tryParse(v) ?? 0;
  }

  /// −/+ with rounding to 2 decimals; clamped at 0 except temperatures.
  void _bump(double delta) {
    final next = double.parse((_numericVal + delta).toStringAsFixed(2));
    final v = widget.sensor.allowsNegative ? next : (next < 0 ? 0.0 : next);
    widget.onManualChange?.call(formatNum(v));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sensor;
    final scheme = Theme.of(context).colorScheme;
    final tone = s.toneFor(widget.displayVal);
    final (accent, textColor) = toneColors(context, tone);
    final label = sensorLabel(context, s);
    final unit = sensorUnit(context, s);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -6,
            end: -6,
            child: Container(width: 8, height: 8, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
          ),
          Column(
            children: [
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: 0.2)),
                    boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.25), blurRadius: 20)],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(sensorIcon(s.key), size: 18, color: textColor),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: textColor),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(child: widget.manual ? _manualBody(context, accent, label, unit) : _liveBody(unit)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _liveBody(String unit) {
    return Stack(
      children: [
        Center(child: GaugeChart(value: widget.displayVal, unit: unit, sensor: widget.sensor)),
        if (widget.isLive && widget.sensor.key == 'Soil_Moisture')
          PositionedDirectional(
            top: 4,
            end: 4,
            child: SizedBox(
              width: 12,
              height: 12,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _ping,
                    builder: (_, _) => Transform.scale(
                      scale: 1 + _ping.value,
                      child: Opacity(
                        opacity: 0.75 * (1 - _ping.value),
                        child: Container(
                          decoration: const BoxDecoration(color: Color(0xFF34D399), shape: BoxShape.circle),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _manualBody(BuildContext context, Color accent, String label, String unit) {
    final s = widget.sensor;
    final focused = _focus.hasFocus;
    final vKey = s.validationKey;
    final res = vKey == null
        ? FieldResult.valid
        : validateField(vKey, widget.manualInput, lang: context.isArabic ? 'ar' : 'en');
    final msgColor = res.isError ? const Color(0xFFE11D48) : const Color(0xFFF59E0B);
    final border = res.isError ? msgColor : (focused ? accent : accent.withValues(alpha: 0.4));
    final step = s.step;

    Widget stepButton(String glyph, double delta, String semantic) => Semantics(
      button: true,
      label: semantic,
      child: InkWell(
        onTap: () => _bump(delta),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(glyph, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: accent, height: 1)),
        ),
      ),
    );

    return Column(
      children: [
        Expanded(child: Center(child: GaugeChart(value: _numericVal, unit: unit, sensor: s))),
        const SizedBox(height: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          constraints: const BoxConstraints(maxWidth: 230),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border, width: 2),
            color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.6),
            boxShadow: [
              if (focused) BoxShadow(color: accent.withValues(alpha: 0.2), spreadRadius: 3),
              BoxShadow(color: accent.withValues(alpha: focused ? 0.4 : 0.15), blurRadius: focused ? 22 : 14),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                stepButton('−', -step, 'decrease $label'),
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _focus,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.numberWithOptions(decimal: true, signed: s.allowsNegative),
                    inputFormatters: [
                      FilteringTextInputFormatter.deny(RegExp(s.allowsNegative ? r'[eE+]' : r'[eE+\-]')),
                    ],
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: accent),
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                    onChanged: (v) => widget.onManualChange?.call(normalizeDigits(v)),
                    onTapOutside: (_) => _focus.unfocus(),
                  ),
                ),
                stepButton('+', step, 'increase $label'),
              ],
            ),
          ),
        ),
        if (res.message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              res.message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: msgColor),
            ),
          )
        else if (unit.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              unit,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: context.palette.dark ? Colors.grey.shade400 : Colors.grey),
            ),
          ),
      ],
    );
  }
}
