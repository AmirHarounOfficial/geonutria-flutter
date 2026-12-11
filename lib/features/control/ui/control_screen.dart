import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/utils/translate.dart';
import '../../../core/widgets/diagnostics_panel.dart';
import '../../dashboard/bloc/history_cubit.dart' show LoadState;
import '../bloc/control_cubit.dart';
import 'widgets/actuator_card.dart';
import 'widgets/automation_timer.dart' show kRose;
import 'widgets/irrigation_plan_sheet.dart';
import 'widgets/schedule_builder_sheet.dart';
import 'widgets/schedule_item.dart';

/// Control tab: port of web `views/ControlAutomationView.js`.
///
/// Two panels (manual | automation), the "Smart irrigation (ET₀)" planner,
/// live automation timers, the rule builder and AI-suggested schedules.
class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key});

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  String _panel = 'manual';

  // Web `displayExplanation`: the parsed explanation, re-translated when the
  // language changes.
  String _displayExplanation = '';
  String _translatedFrom = '';
  String _translatedLang = '';
  int _translateSeq = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _retranslate(context.read<ControlCubit>().state.parsedExplanation);
  }

  void _retranslate(String explanation) {
    final lang = context.isArabic ? 'ar' : 'en';
    if (explanation == _translatedFrom && lang == _translatedLang) return;
    _translatedFrom = explanation;
    _translatedLang = lang;
    final seq = ++_translateSeq;
    if (explanation.isEmpty) {
      if (_displayExplanation.isNotEmpty) {
        setState(() => _displayExplanation = '');
      }
      return;
    }
    TextTranslator.translate(explanation, lang).then((t) {
      if (mounted && seq == _translateSeq) {
        setState(() => _displayExplanation = t);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ControlCubit, ControlState>(
      listenWhen: (a, b) => a.parsedExplanation != b.parsedExplanation,
      listener: (context, s) => _retranslate(s.parsedExplanation),
      builder: (context, state) {
        final scheme = Theme.of(context).colorScheme;
        final palette = context.palette;
        if (state.state == LoadState.initial ||
            state.state == LoadState.loading) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.accent,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${context.wt('control.title')}...',
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _header(context),
            const SizedBox(height: 24),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _panel == 'manual'
                  ? _ManualPanel(key: const ValueKey('manual'), state: state)
                  : _AutomationPanel(
                      key: const ValueKey('automation'),
                      state: state,
                      displayExplanation: _displayExplanation,
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _header(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.palette;
    final ar = context.isArabic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.bolt, size: 24, color: palette.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.wt('control.title'),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          context.wt('control.smartScheduleDesc'),
          style: TextStyle(
            fontSize: 13.5,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 44,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                colors: [const Color(0xFF0284C7), palette.night],
              ),
            ),
            child: TextButton.icon(
              onPressed: () => openIrrigationPlan(context),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.water_drop_outlined, size: 16),
              label: Text(
                ar ? 'خطة ري ذكية (ET₀)' : 'Smart irrigation (ET₀)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Panel switcher: two equal halves, short labels on phones.
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.onSurface.withValues(alpha: 0.1)),
          ),
          child: Row(
            children: [
              _panelButton(
                'manual',
                Icons.power_settings_new,
                context.wt('control.manualControl'),
              ),
              const SizedBox(width: 4),
              _panelButton(
                'automation',
                Icons.psychology_outlined,
                ar ? 'الجدولة الذكية' : 'Smart schedule',
                semantics: context.wt('control.aiAutomation'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _panelButton(
    String id,
    IconData icon,
    String label, {
    String? semantics,
  }) {
    final selected = _panel == id;
    final accent = context.palette.accent;
    final muted = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.6);
    return Expanded(
      child: Semantics(
        selected: selected,
        label: semantics,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _panel = id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: selected ? accent.withValues(alpha: 0.1) : null,
              borderRadius: BorderRadius.circular(8),
              border: selected
                  ? Border(bottom: BorderSide(color: accent, width: 2))
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 15, color: selected ? accent : muted),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: selected ? accent : muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// MANUAL CONTROL PANEL
// ═════════════════════════════════════════════════════════════════════════════
class _ManualPanel extends StatelessWidget {
  const _ManualPanel({super.key, required this.state});

  final ControlState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ControlCubit>();
    final scheme = Theme.of(context).colorScheme;
    final auto = state.automation;
    final rules = auto?.rulesByActuator ?? const {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.actuators.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(48),
              child: Column(
                children: [
                  Icon(
                    Icons.bolt,
                    size: 48,
                    color: scheme.onSurface.withValues(alpha: 0.15),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    context.wt('control.noActuators'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: scheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (final a in state.actuators) ...[
            ActuatorCard(
              key: ValueKey(a.id),
              actuator: a,
              isOn: state.isOn(a),
              automation: auto?.actuators['${a.id}'],
              rules: rules[a.id] ?? const [],
            ),
            const SizedBox(height: 16),
          ],
        const SizedBox(height: 4),
        Center(
          child: TextButton.icon(
            onPressed: () {
              cubit.fetchActuators();
              cubit.fetchStates();
            },
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 44),
              foregroundColor: scheme.onSurface.withValues(alpha: 0.7),
            ),
            icon: const Icon(Icons.refresh, size: 16),
            label: Text(
              context.wt('dashboard.refresh'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// AI AUTOMATION PANEL
// ═════════════════════════════════════════════════════════════════════════════
class _AutomationPanel extends StatelessWidget {
  const _AutomationPanel({
    super.key,
    required this.state,
    required this.displayExplanation,
  });

  final ControlState state;
  final String displayExplanation;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ControlCubit>();
    final palette = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final ar = context.isArabic;
    final muted = scheme.onSurface.withValues(alpha: 0.55);
    final canGenerate = !state.suggesting && state.actuators.isNotEmpty;
    final statusById = state.automation?.byId ?? const {};
    final newRule = context
        .wt('control.newRule')
        .replaceFirst(RegExp(r'^\+\s*'), '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Generate AI schedule ─────────────────────────────────────────
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            palette.accent.withValues(alpha: 0.2),
                            const Color(0xFF8B5CF6).withValues(alpha: 0.2),
                          ],
                        ),
                      ),
                      child: Icon(
                        Icons.auto_awesome,
                        size: 22,
                        color: palette.accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.wt('control.generateSchedule'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            context.wt('control.smartScheduleDesc'),
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: Opacity(
                    opacity: canGenerate ? 1 : 0.5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: LinearGradient(
                          colors: [palette.accent, palette.accentStrong],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: palette.accent.withValues(alpha: 0.3),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: TextButton.icon(
                        onPressed: canGenerate ? cubit.generateSchedule : null,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          disabledForegroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: state.suggesting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.psychology_outlined, size: 16),
                        label: Text(
                          state.suggesting
                              ? context.wt('control.generating')
                              : context.wt('control.generateSchedule'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (state.suggestionError.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kRose.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kRose.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: kRose,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            state.suggestionError,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFE11D48),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        // ── Diagnostics panel (streamed output) ─────────────────────────
        if (state.streamContent.isNotEmpty ||
            state.thinkingContent.isNotEmpty) ...[
          const SizedBox(height: 16),
          DiagnosticsPanel(
            isStreaming: state.suggesting,
            streamContent: state.streamContent,
            thinkingContent: state.thinkingContent,
            isThinking: state.isThinking,
            isComplete: state.isComplete,
            hasError: state.suggestionError.isNotEmpty,
            errorMessage: state.suggestionError,
            onRetry: cubit.generateSchedule,
            onNewAnalysis: cubit.clearStream,
          ),
        ],

        // ── Suggested rules ─────────────────────────────────────────────
        if (state.parsedSchedule.isNotEmpty) ...[
          const SizedBox(height: 24),
          _SuggestionsCard(
            state: state,
            displayExplanation: displayExplanation,
          ),
        ],

        // ── Active schedules ────────────────────────────────────────────
        const SizedBox(height: 24),
        Row(
          children: [
            Icon(Icons.schedule, size: 16, color: muted),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.wt('control.activeSchedules').toUpperCase(),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.onSurface.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${state.schedules.length}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: muted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _SoftButton(
                color: const Color(0xFF0284C7),
                icon: Icons.water_drop_outlined,
                label: ar ? 'خطة ري ذكية (ET₀)' : 'Smart irrigation (ET₀)',
                onTap: () => openIrrigationPlan(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SoftButton(
                color: palette.accent,
                icon: Icons.add,
                label: newRule,
                onTap: () => openScheduleBuilder(context, null),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (state.schedules.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  Icon(
                    Icons.edit_calendar_outlined,
                    size: 36,
                    color: scheme.onSurface.withValues(alpha: 0.1),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.wt('control.noSchedules'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
          )
        else
          for (final s in state.schedules) ...[
            ScheduleItem(
              key: ValueKey(s.id),
              schedule: s,
              statusItem: s.id == null ? null : statusById[s.id],
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _SuggestionsCard extends StatelessWidget {
  const _SuggestionsCard({
    required this.state,
    required this.displayExplanation,
  });

  final ControlState state;
  final String displayExplanation;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ControlCubit>();
    final palette = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final ar = context.isArabic;
    final rules = state.parsedSchedule;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        Icons.edit_calendar_outlined,
                        size: 16,
                        color: palette.accent,
                      ),
                      Text(
                        context.wt('control.applySchedule'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      ControlChip(
                        '${rules.length} ${ar ? 'قاعدة' : 'rules'}',
                        color: palette.accent,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: state.applyingAll ? null : cubit.applyAllSchedules,
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.leaf,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: state.applyingAll
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check, size: 14),
                  label: Text(
                    context.wt('control.applyAll'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            for (final rule in rules) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: scheme.onSurface.withValues(alpha: 0.05),
                  ),
                  color: scheme.onSurface.withValues(alpha: 0.02),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: palette.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${rule['schedule_name'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              ControlChip(
                                describeTrigger(
                                  context,
                                  triggerType: rule['trigger_type']?.toString(),
                                  cronExpression: rule['cron_expression'],
                                  thresholdConfig: rule['threshold_config'],
                                ),
                                color: scheme.onSurface,
                                bg: scheme.onSurface.withValues(alpha: 0.05),
                              ),
                              ControlChip(
                                _actionText(context, rule['action_payload']),
                                color: palette.leaf,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (displayExplanation.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                context.wt('control.aiExplanation'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: palette.accent,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                displayExplanation,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: scheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _actionText(BuildContext context, dynamic payload) {
    final p = payload is Map ? payload : const {};
    final base = describeAction(context, p['action']);
    final d = p['duration_minutes'];
    final has = d != null && d != 0 && d != '' && d != false;
    return has
        ? '$base · ${jsNum(d)} ${context.isArabic ? 'دقيقة' : 'min'}'
        : base;
  }
}

class _SoftButton extends StatelessWidget {
  const _SoftButton({
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    style: TextButton.styleFrom(
      backgroundColor: color.withValues(alpha: 0.1),
      foregroundColor: color,
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    icon: Icon(icon, size: 14),
    label: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
    ),
  );
}
