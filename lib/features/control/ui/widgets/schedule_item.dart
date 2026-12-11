import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';
import '../../bloc/control_cubit.dart';
import '../../data/control_models.dart';
import 'actuator_card.dart';
import 'automation_timer.dart';
import 'schedule_builder_sheet.dart';

/// JS number-to-string for values that came from JSON (`40.0` → `40`).
String jsNum(dynamic v) {
  if (v == null) return '';
  if (v is double && v.isFinite && v == v.truncateToDouble()) {
    return v.toInt().toString();
  }
  return '$v';
}

/// `describeTrigger` from ControlAutomationView.js: "⏰ 06:00 · Mon, Wed",
/// "📊 Soil Moisture < 25", or "🤖 AI Suggested".
String describeTrigger(
  BuildContext context, {
  required String? triggerType,
  dynamic cronExpression,
  dynamic thresholdConfig,
}) {
  final ar = context.isArabic;
  if (triggerType == 'cron') {
    final expr = cronExpression == null ? null : '$cronExpression';
    final h = cronToHuman(expr);
    if (h == null) return '⏰ ${expr ?? ''}';
    final time =
        '${'${h.hour}'.padLeft(2, '0')}:${'${h.minute}'.padLeft(2, '0')}';
    final days = h.days.length == 7
        ? (ar ? 'كل يوم' : 'every day')
        : h.days.map((d) => context.wt('control.day$d')).join(ar ? '، ' : ', ');
    return '⏰ $time · $days';
  }
  if (triggerType == 'threshold') {
    final th = asMap(maybeParseJson(thresholdConfig));
    final sensor = th['sensor']?.toString();
    final labels = ar ? kMetricLabelsAr : kMetricLabelsEn;
    final metric = labels[sensor] ?? sensor ?? '';
    return '📊 $metric ${th['operator'] ?? ''} ${jsNum(th['value'])}'.trim();
  }
  return '🤖 ${context.wt('control.aiSuggested')}';
}

/// `describeAction`: ON / OFF labels, else the action upper-cased.
String describeAction(BuildContext context, dynamic action) {
  if (action == 'on') return context.wt('control.pumpOn');
  if (action == 'off') return context.wt('control.pumpOff');
  return (action ?? '').toString().toUpperCase();
}

/// Rounded label chip used under schedules and suggestions.
class ControlChip extends StatelessWidget {
  const ControlChip(this.text, {super.key, required this.color, this.bg});
  final String text;
  final Color color;
  final Color? bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: bg ?? color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
    ),
  );
}

/// One rule in the "Active Schedules" list.
class ScheduleItem extends StatelessWidget {
  const ScheduleItem({super.key, required this.schedule, this.statusItem});

  final Schedule schedule;
  final StatusSchedule? statusItem;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ControlCubit>();
    final palette = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final ar = context.isArabic;
    final active = schedule.isActive;
    final s = schedule;
    final trigger = describeTrigger(
      context,
      triggerType: s.triggerTypeRaw,
      cronExpression: s.raw['cron_expression'],
      thresholdConfig: s.raw['threshold_config'],
    );
    final type = s.actuatorType;
    final typeKey = kActuatorTypeLabelKey[type];
    final duration = s.actionPayload['duration_minutes'];
    final hasDuration =
        duration != null && duration != 0 && duration != '' && duration != false;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: active ? 1 : 0.6,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active
                ? palette.leaf.withValues(alpha: 0.3)
                : scheme.onSurface.withValues(alpha: 0.05),
          ),
          color: active
              ? palette.leaf.withValues(alpha: 0.06)
              : scheme.onSurface.withValues(alpha: 0.02),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 12,
              height: 12,
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active
                    ? palette.leaf
                    : scheme.onSurface.withValues(alpha: 0.2),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: palette.leaf.withValues(alpha: 0.5),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.name ?? s.actuatorName ?? 'Schedule',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              trigger,
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                      GnToggleSwitch(
                        isOn: active,
                        large: true,
                        label: s.name,
                        onToggle: s.id == null
                            ? null
                            : () => cubit.toggleSchedule(s.id!),
                      ),
                      IconButton(
                        tooltip: ar ? 'تعديل القاعدة' : 'Edit rule',
                        onPressed: () => openScheduleBuilder(context, s),
                        icon: Icon(
                          Icons.schedule,
                          size: 18,
                          color: palette.leaf,
                        ),
                      ),
                      IconButton(
                        tooltip: ar ? 'حذف القاعدة' : 'Delete rule',
                        onPressed: s.id == null
                            ? null
                            : () => cubit.deleteSchedule(s.id!),
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: kRose,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ControlChip(
                        describeAction(context, s.actionPayload['action']),
                        color: palette.accent,
                      ),
                      if (hasDuration)
                        ControlChip(
                          '${jsNum(duration)} ${ar ? 'دقيقة' : 'min'}',
                          color: const Color(0xFF3B82F6),
                        ),
                      if (type != null)
                        ControlChip(
                          typeKey != null
                              ? context.wt('control.$typeKey')
                              : type,
                          color: scheme.onSurface.withValues(alpha: 0.6),
                          bg: scheme.onSurface.withValues(alpha: 0.05),
                        ),
                    ],
                  ),
                  ScheduleCountdown(item: statusItem),
                  if (s.aiExplanation != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      s.aiExplanation!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.5,
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
