import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';
import '../../bloc/control_cubit.dart';
import '../../data/control_models.dart';

/// Port of web `components/AutomationTimer.js`: live countdowns for the
/// Control screen. The server owns the schedule; this only displays when the
/// next ON/OFF happens and how close a sensor rule is to firing.

const kEmerald = Color(0xFF10B981);
const kAmber = Color(0xFFF59E0B);
const kRose = Color(0xFFF43F5E);

/// `formatDuration(totalSeconds, lang)`.
String formatDuration(int? totalSeconds, {required bool ar}) {
  if (totalSeconds == null) return '';
  final s = totalSeconds < 0 ? 0 : totalSeconds;
  final d = s ~/ 86400;
  final h = (s % 86400) ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  if (d > 0) return ar ? '$d يوم $h س' : '${d}d ${h}h';
  if (h > 0) return ar ? '$h س $m د' : '${h}h ${m}m';
  return '${'$m'.padLeft(2, '0')}:${'$sec'.padLeft(2, '0')}';
}

class _Txt {
  const _Txt(this.ar);
  final bool ar;
  String get onIn => ar ? 'يشتغل خلال' : 'Turns ON in';
  String get offIn => ar ? 'يقفل خلال' : 'Turns OFF in';
  String get runningOff => ar ? 'شغال - يقفل خلال' : 'Running - OFF in';
  String get ruleNear => ar ? 'قرب يشتغل' : 'Close to trigger';
  String get ruleMet => ar ? 'الشرط متحقق' : 'Condition met';
  String get ruleFar => ar ? 'بعيد عن حد التشغيل' : 'Far from trigger';
  String get noData =>
      ar ? 'في انتظار قراءة الحساس' : 'Waiting for a sensor reading';
  String get triggerAt => ar ? 'يشتغل عند' : 'Triggers at';
}

/// Rebuilds [builder] every second with the cubit's `secondsUntil`.
class _Ticking extends StatelessWidget {
  const _Ticking({required this.builder});
  final Widget Function(BuildContext, int? Function(String?)) builder;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ControlCubit>();
    return ValueListenableBuilder<int>(
      valueListenable: cubit.tick,
      builder: (context, _, _) => builder(context, cubit.secondsUntil),
    );
  }
}

/// Strip on an actuator card: pending OFF countdown, next scheduled event,
/// and the threshold rule closest to firing.
class ActuatorTimer extends StatelessWidget {
  const ActuatorTimer({super.key, this.info, this.rules = const []});

  final ActuatorAutomation? info;
  final List<StatusSchedule> rules;

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final tx = _Txt(ar);
    final pending = info != null && info!.hasPending;
    final next = info != null && info!.hasNext;
    StatusSchedule? rule;
    if (rules.isNotEmpty) {
      final sorted = [...rules]
        ..sort(
          (a, b) => (b.threshold?.closeness ?? 0).compareTo(
            a.threshold?.closeness ?? 0,
          ),
        );
      rule = sorted.first;
    }
    if (!pending && !next && rule == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.02),
        border: Border(
          top: BorderSide(color: scheme.onSurface.withValues(alpha: 0.06)),
        ),
      ),
      child: _Ticking(
        builder: (context, secondsUntil) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pending)
              _Row(
                icon: Icons.power_settings_new,
                tone: kRose,
                label: tx.runningOff,
                value: formatDuration(
                  secondsUntil(info!.pendingOffAt),
                  ar: ar,
                ),
              ),
            if (!pending && next)
              _Row(
                icon: info!.nextAction == 'off'
                    ? Icons.power_off_outlined
                    : Icons.power_settings_new,
                tone: info!.nextAction == 'off' ? kRose : palette.leaf,
                label: info!.nextAction == 'off' ? tx.offIn : tx.onIn,
                value: formatDuration(secondsUntil(info!.nextAt), ar: ar),
                hint: info!.nextName,
              ),
            if (rule != null) ...[
              if (pending || next) const SizedBox(height: 8),
              RuleProximity(rule: rule),
            ],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.tone,
    required this.label,
    required this.value,
    this.hint,
  });

  final IconData icon;
  final Color tone;
  final String label;
  final String value;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(Icons.timer_outlined, size: 13, color: context.palette.accent),
        const SizedBox(width: 6),
        Icon(icon, size: 13, color: tone),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
            fontFeatures: const [FontFeature.tabularFigures()],
            color: scheme.onSurface,
          ),
        ),
        if (hint != null && hint!.isNotEmpty) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hint!,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                color: scheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// How close a sensor rule is to firing: label, current value, target and a
/// progress bar `max(4, pct)%` wide (met = emerald, near = amber).
class RuleProximity extends StatelessWidget {
  const RuleProximity({super.key, required this.rule});

  final StatusSchedule rule;

  @override
  Widget build(BuildContext context) {
    final en = !context.isArabic;
    final tx = _Txt(!en);
    final th = rule.threshold ?? const RuleThreshold();
    final label = en ? th.labelEn : th.labelAr;
    final pct = (th.closeness * 100).round();
    final st = th.state;
    final palette = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final barColor = st == 'met'
        ? kEmerald
        : st == 'near'
        ? kAmber
        : palette.leaf.withValues(alpha: 0.5);
    final iconColor = st == 'met'
        ? kEmerald
        : st == 'near'
        ? kAmber
        : palette.leaf;
    final icon = st == 'met'
        ? Icons.check_circle_outline
        : st == 'near'
        ? Icons.warning_amber_rounded
        : Icons.speed;
    final stateText = switch (st) {
      'met' => tx.ruleMet,
      'near' => tx.ruleNear,
      'far' => tx.ruleFar,
      _ => tx.noData,
    };
    final muted = scheme.onSurface.withValues(alpha: 0.55);
    String fmtValue(dynamic v) => v == null ? '' : '$v';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(icon, size: 13, color: iconColor),
            Text(
              label ?? th.sensor ?? '',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            if (th.current != null)
              Text(
                '${th.current!.toStringAsFixed(1)}${th.unit}',
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
              ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '→ ${tx.triggerAt} '),
                  TextSpan(
                    text:
                        '\u2066${th.operator ?? ''} ${fmtValue(th.value)}${th.unit}\u2069',
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ],
              ),
              style: TextStyle(fontSize: 12, color: muted),
            ),
            Text(
              stateText,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        if (st != 'no_data') ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Container(
              height: 6,
              color: scheme.onSurface.withValues(alpha: 0.06),
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: (pct < 4 ? 4 : (pct > 100 ? 100 : pct)) / 100,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 700),
                  color: barColor,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Line under a schedule in the rules list.
class ScheduleCountdown extends StatelessWidget {
  const ScheduleCountdown({super.key, this.item});

  final StatusSchedule? item;

  @override
  Widget build(BuildContext context) {
    final it = item;
    if (it == null || !it.isActive) return const SizedBox.shrink();
    if (it.triggerType == 'threshold' && it.threshold != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: RuleProximity(rule: it),
      );
    }
    if (it.nextRunAt == null) return const SizedBox.shrink();
    final ar = context.isArabic;
    final tx = _Txt(ar);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _Ticking(
        builder: (context, secondsUntil) => Row(
          children: [
            Icon(Icons.timer_outlined, size: 12, color: context.palette.accent),
            const SizedBox(width: 6),
            Text(
              it.action == 'off' ? tx.offIn : tx.onIn,
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              formatDuration(secondsUntil(it.nextRunAt), ar: ar),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
            if (it.lastStatus == 'failed' && it.lastError != null) ...[
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '⚠ ${it.lastError}',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: const TextStyle(fontSize: 11, color: kRose),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

