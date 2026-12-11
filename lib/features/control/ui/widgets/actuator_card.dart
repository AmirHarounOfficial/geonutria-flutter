import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';
import '../../bloc/control_cubit.dart';
import '../../data/control_models.dart';
import 'automation_timer.dart';

/// `ACTUATOR_META` from ControlAutomationView.js.
class ActuatorMeta {
  const ActuatorMeta(this.icon, this.color, this.activeColor, this.label);
  final IconData icon;
  final Color? color; // null = theme accent
  final Color? activeColor; // null = theme accent soft
  final String label;

  static ActuatorMeta of(String? deviceType) => switch (deviceType) {
    'Pump' => const ActuatorMeta(
      Icons.water_drop_outlined,
      Color(0xFF3B82F6),
      Color(0xFF22C55E),
      'pump',
    ),
    'LED' => const ActuatorMeta(
      Icons.lightbulb_outline,
      Color(0xFFF59E0B),
      Color(0xFFFBBF24),
      'led',
    ),
    'RGB' => const ActuatorMeta(
      Icons.palette_outlined,
      Color(0xFF8B5CF6),
      Color(0xFFA78BFA),
      'rgb',
    ),
    'Valve' => const ActuatorMeta(
      Icons.water_drop_outlined,
      Color(0xFF06B6D4),
      Color(0xFF22D3EE),
      'valve',
    ),
    'Fan' => const ActuatorMeta(
      Icons.air,
      Color(0xFF64748B),
      Color(0xFF94A3B8),
      'fan',
    ),
    _ => const ActuatorMeta(Icons.bolt, null, null, 'other'),
  };
}

/// Animated pill switch (`ToggleSwitch`), always laid out left-to-right.
class GnToggleSwitch extends StatelessWidget {
  const GnToggleSwitch({
    super.key,
    required this.isOn,
    required this.onToggle,
    this.disabled = false,
    this.large = true,
    this.label,
  });

  final bool isOn;
  final VoidCallback? onToggle;
  final bool disabled;
  final bool large;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final w = large ? 64.0 : 48.0;
    final h = large ? 32.0 : 24.0;
    final dot = large ? 26.0 : 18.0;
    final leaf = context.palette.leaf;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      toggled: isOn,
      label: label,
      button: true,
      child: Opacity(
        opacity: disabled ? 0.5 : 1,
        child: GestureDetector(
          onTap: disabled ? null : onToggle,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: w,
            height: h,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(h),
              gradient: isOn
                  ? LinearGradient(colors: [leaf, const Color(0xFF4ADE80)])
                  : null,
              color: isOn ? null : scheme.onSurface.withValues(alpha: 0.15),
              boxShadow: isOn
                  ? [
                      BoxShadow(
                        color: leaf.withValues(alpha: 0.4),
                        blurRadius: 16,
                      ),
                    ]
                  : null,
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                alignment: isOn ? Alignment.centerRight : Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Container(
                    width: dot,
                    height: dot,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Colors.black26, blurRadius: 3),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Single actuator card: optimistic ON/OFF switch, automation strip, and the
/// RGB / brightness controls for lights.
class ActuatorCard extends StatefulWidget {
  const ActuatorCard({
    super.key,
    required this.actuator,
    required this.isOn,
    this.automation,
    this.rules = const [],
  });

  final Actuator actuator;
  final bool isOn;
  final ActuatorAutomation? automation;
  final List<StatusSchedule> rules;

  @override
  State<ActuatorCard> createState() => _ActuatorCardState();
}

class _ActuatorCardState extends State<ActuatorCard> {
  late bool _localOn = widget.isOn;
  late Map<String, int> _rgb;
  late int _brightness;
  bool _sending = false;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    final s = widget.actuator.state;
    final r = toInt(s['r']);
    _rgb = (r != null && r != 0)
        ? {
            'r': r,
            'g': toInt(s['g']) ?? 0,
            'b': toInt(s['b']) ?? 0,
            'brightness': _orDefault(toInt(s['brightness']), 100),
          }
        : {'r': 255, 'g': 200, 'b': 100, 'brightness': 100};
    _brightness = _orDefault(toInt(s['brightness']), 100);
  }

  static int _orDefault(int? v, int d) => (v == null || v == 0) ? d : v;

  @override
  void didUpdateWidget(covariant ActuatorCard old) {
    super.didUpdateWidget(old);
    if (old.isOn != widget.isOn) _localOn = widget.isOn;
  }

  Future<void> _send(Map<String, dynamic> command, {bool? revertTo}) async {
    setState(() => _sending = true);
    try {
      await context.read<ControlCubit>().command(widget.actuator.id, command);
    } catch (_) {
      if (mounted && revertTo != null) setState(() => _localOn = revertTo);
    }
    if (mounted) setState(() => _sending = false);
  }

  void _toggle() {
    final next = !_localOn;
    setState(() => _localOn = next); // optimistic
    _send({'action': next ? 'on' : 'off'}, revertTo: !next);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.actuator;
    final meta = ActuatorMeta.of(a.rawType);
    final palette = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final on = _localOn;
    final iconColor = on
        ? (meta.activeColor ?? palette.accentSoft)
        : (meta.color ?? palette.accent);
    final typeLabel = context.wt('control.${meta.label}');
    final subtitle =
        '${(typeLabel.isNotEmpty ? typeLabel : (a.rawType ?? '')).toUpperCase()}'
        '${a.location != null ? ' • ${a.location}' : ''}';
    final isLight = a.rawType == 'RGB' || a.rawType == 'LED';

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: on
              ? palette.leaf.withValues(alpha: 0.35)
              : scheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              gradient: on
                  ? LinearGradient(
                      begin: AlignmentDirectional.centerStart,
                      end: AlignmentDirectional.centerEnd,
                      colors: [
                        palette.leaf.withValues(alpha: 0.12),
                        Colors.transparent,
                      ],
                    )
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: on
                        ? palette.leaf.withValues(alpha: 0.2)
                        : scheme.onSurface.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(meta.icon, size: 20, color: iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 0.5,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurface.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: on
                        ? palette.leaf.withValues(alpha: 0.15)
                        : scheme.onSurface.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    on ? context.wt('control.pumpOn') : context.wt('control.pumpOff'),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                      color: on
                          ? palette.leaf
                          : scheme.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                GnToggleSwitch(
                  isOn: on,
                  onToggle: _toggle,
                  disabled: _sending,
                  label: a.name,
                ),
              ],
            ),
          ),
          ActuatorTimer(info: widget.automation, rules: widget.rules),
          if (isLight) ...[
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: scheme.onSurface.withValues(alpha: 0.05),
                    ),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      size: 14,
                      color: palette.accent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      a.rawType == 'RGB'
                          ? context.wt('control.colorPicker')
                          : context.wt('control.brightness'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              child: _expanded
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: a.rawType == 'RGB' ? _rgbControls() : _ledControls(),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ],
      ),
    );
  }

  Widget _applyButton(List<Color> colors, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Opacity(
      opacity: _sending ? 0.5 : 1,
      child: InkWell(
        onTap: _sending ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: colors),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              context.wt('control.applySchedule'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _slider({
    required Widget lead,
    required int value,
    required int max,
    required Color color,
    required String suffix,
    required ValueChanged<int> onChanged,
  }) {
    final muted = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    return Row(
      children: [
        SizedBox(width: 18, child: lead),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: color,
              thumbColor: color,
              trackHeight: 4,
            ),
            child: Slider(
              value: value.clamp(0, max).toDouble(),
              min: 0,
              max: max.toDouble(),
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            '$value$suffix',
            textAlign: TextAlign.end,
            style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: muted),
          ),
        ),
      ],
    );
  }

  Widget _rgbControls() {
    const channels = [
      ('R', 'r', Color(0xFFEF4444)),
      ('G', 'g', Color(0xFF22C55E)),
      ('B', 'b', Color(0xFF3B82F6)),
    ];
    final accent = context.palette.accent;
    final r = _rgb['r']!, g = _rgb['g']!, b = _rgb['b']!;
    final br = _rgb['brightness']!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        for (final (label, key, color) in channels)
          _slider(
            lead: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            value: _rgb[key]!,
            max: 255,
            color: color,
            suffix: '',
            onChanged: (v) => setState(() => _rgb = {..._rgb, key: v}),
          ),
        _slider(
          lead: Text('☀', style: TextStyle(fontSize: 12, color: accent)),
          value: br,
          max: 100,
          color: accent,
          suffix: '%',
          onChanged: (v) => setState(() => _rgb = {..._rgb, 'brightness': v}),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Opacity(
              opacity: br / 100,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Color.fromARGB(255, r, g, b),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white24),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'rgb($r,$g,$b) @ $br%',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 10.5,
                fontFamily: 'monospace',
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
        _applyButton(
          const [Color(0xFF8B5CF6), Color(0xFFA78BFA)],
          () => _send({'action': 'set_rgb', 'value': Map<String, int>.of(_rgb)}),
        ),
      ],
    );
  }

  Widget _ledControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        _slider(
          lead: Icon(
            Icons.lightbulb_outline,
            size: 14,
            color: context.palette.accent.withValues(alpha: 0.6),
          ),
          value: _brightness,
          max: 100,
          color: const Color(0xFFF59E0B),
          suffix: '%',
          onChanged: (v) => setState(() => _brightness = v),
        ),
        _applyButton(
          const [Color(0xFFF59E0B), Color(0xFFFBBF24)],
          () => _send({'action': 'set_brightness', 'value': _brightness}),
        ),
      ],
    );
  }
}
