import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';
import '../../../../core/validation/validation_rules.dart';
import '../../../../core/widgets/validated_field.dart';
import '../../bloc/control_cubit.dart';
import '../../data/control_models.dart';

/// Opens the rule builder (web `ScheduleBuilderModal`) as a bottom sheet.
/// [editing] null creates a new rule.
Future<void> openScheduleBuilder(BuildContext context, Schedule? editing) {
  final cubit = context.read<ControlCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: ScheduleBuilderSheet(editing: editing),
    ),
  );
}

class ScheduleBuilderSheet extends StatefulWidget {
  const ScheduleBuilderSheet({super.key, this.editing});

  final Schedule? editing;

  @override
  State<ScheduleBuilderSheet> createState() => _ScheduleBuilderSheetState();
}

class _ScheduleBuilderSheetState extends State<ScheduleBuilderSheet> {
  String _triggerType = 'cron';
  String _actuatorId = '';
  final _name = TextEditingController();

  String _frequency = 'recurring';
  List<String> _selectedDays = [];
  final _hour = TextEditingController(text: '8');
  final _minute = TextEditingController(text: '0');

  String _sensor = '';
  String _operator = '<';
  final _threshold = TextEditingController();
  String _targetDeviceId = '';

  String _action = 'on';
  final _duration = TextEditingController(text: '10');

  List<SensorDevice> _sensorDevices = const [];
  bool _loadingDevices = false;

  bool _submitted = false;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    final cubit = context.read<ControlCubit>();
    if (e != null) {
      _actuatorId = e.actuatorId == 0 ? '' : '${e.actuatorId}';
      _name.text = e.name ?? '';
      _triggerType = e.triggerTypeRaw?.isNotEmpty == true
          ? e.triggerTypeRaw!
          : 'cron';
      if (e.cronExpression != null) {
        final p = parseCron(e.cronExpression);
        _frequency = p.frequency;
        _selectedDays = [...p.selectedDays];
        _hour.text = p.hour;
        _minute.text = p.minute;
      }
      final payload = e.actionPayload;
      _action = _truthy(payload['action']) ? '${payload['action']}' : 'on';
      _duration.text = _truthy(payload['duration_minutes'])
          ? _num(payload['duration_minutes'])
          : '';
      final th = e.thresholdConfig ?? const {};
      _sensor = _truthy(th['sensor']) ? '${th['sensor']}' : '';
      _operator = _truthy(th['operator']) ? '${th['operator']}' : '<';
      _threshold.text = _truthy(th['value']) ? _num(th['value']) : '';
      _targetDeviceId = _truthy(th['device_id']) ? _num(th['device_id']) : '';
    } else {
      final first = cubit.state.actuators.isNotEmpty
          ? cubit.state.actuators.first.id
          : null;
      _actuatorId = first == null ? '' : '$first';
    }
    _fetchSensorDevices(cubit);
  }

  Future<void> _fetchSensorDevices(ControlCubit cubit) async {
    setState(() => _loadingDevices = true);
    final list = await cubit.fetchSensorDevices();
    if (!mounted) return;
    setState(() {
      _sensorDevices = list;
      _loadingDevices = false;
    });
    _syncMetric();
  }

  static bool _truthy(dynamic v) =>
      v != null && v != false && v != 0 && v != '' && !(v is double && v.isNaN);

  static String _num(dynamic v) {
    if (v is double && v == v.truncateToDouble()) return '${v.toInt()}';
    return '$v';
  }

  List<String> get _deviceMetrics {
    for (final d in _sensorDevices) {
      if ('${d.id}' == _targetDeviceId) return d.metrics;
    }
    return const [];
  }

  /// "Reset metric when device changes": pick the first metric the device
  /// reports when the current one is not among them.
  void _syncMetric() {
    final metrics = _deviceMetrics;
    if (_targetDeviceId.isNotEmpty &&
        metrics.isNotEmpty &&
        !metrics.contains(_sensor)) {
      setState(() => _sensor = metrics.first);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _hour.dispose();
    _minute.dispose();
    _threshold.dispose();
    _duration.dispose();
    super.dispose();
  }

  // ── Validation (HTML `required` / `min` / `max`, plus the duration range) ──
  String get _requiredMsg =>
      context.l('Please fill out this field.', 'يرجى ملء هذا الحقل.');

  String? _rangeError(TextEditingController c, int min, int max) {
    final t = c.text.trim();
    if (t.isEmpty) return null;
    final n = parseNum(t);
    if (n == null) return context.l('Please enter a number.', 'يرجى إدخال رقم.');
    if (n < min) {
      return context.l(
        'Value must be greater than or equal to $min.',
        'يجب أن تكون القيمة $min أو أكثر.',
      );
    }
    if (n > max) {
      return context.l(
        'Value must be less than or equal to $max.',
        'يجب أن تكون القيمة $max أو أقل.',
      );
    }
    return null;
  }

  String? get _actuatorError => _actuatorId.isEmpty ? _requiredMsg : null;
  String? get _nameError => _name.text.isEmpty ? _requiredMsg : null;
  String? get _hourError => _rangeError(_hour, 0, 23);
  String? get _minuteError => _rangeError(_minute, 0, 59);
  String? get _deviceError => _targetDeviceId.isEmpty ? _requiredMsg : null;
  String? get _metricError => _sensor.isEmpty ? _requiredMsg : null;
  String? get _thresholdError {
    final t = _threshold.text.trim();
    if (t.isEmpty) return _requiredMsg;
    return parseNum(t) == null
        ? context.l('Please enter a number.', 'يرجى إدخال رقم.')
        : null;
  }

  bool get _durationValid {
    final t = _duration.text.trim();
    if (t.isEmpty) return true;
    final n = parseNum(t);
    if (n == null || n < 1) return false;
    return !validateField('duration_minutes', t).isError;
  }

  bool get _valid {
    if (_actuatorError != null || _nameError != null || !_durationValid) {
      return false;
    }
    if (_triggerType == 'cron') {
      return _hourError == null && _minuteError == null;
    }
    return _deviceError == null &&
        _metricError == null &&
        _thresholdError == null;
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!_valid || _saving) return;
    final duration = normalizeDigits(_duration.text.trim());
    final payload = <String, dynamic>{
      'actuator_id': int.tryParse(_actuatorId),
      'schedule_name': _name.text.isNotEmpty
          ? _name.text
          : '$_triggerType Rule',
      'trigger_type': _triggerType,
      'is_active': true,
      'action_payload': {
        'action': _action,
        if (duration.isNotEmpty)
          'duration_minutes': parseNum(duration)?.truncate(),
      },
    };
    if (_triggerType == 'cron') {
      payload['cron_expression'] = compileCron(
        frequency: _frequency,
        selectedDays: _selectedDays,
        hour: normalizeDigits(_hour.text),
        minute: normalizeDigits(_minute.text),
      );
    } else {
      payload['threshold_config'] = {
        'sensor': _sensor,
        'operator': _operator,
        'value': parseNum(_threshold.text),
        'device_id': _targetDeviceId.isNotEmpty
            ? int.tryParse(_targetDeviceId)
            : null,
      };
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final err = await context.read<ControlCubit>().saveSchedule(
      payload,
      widget.editing?.id,
    );
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _saveError = err;
      });
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────
  InputDecoration _dec({String? hint, String? error}) => InputDecoration(
    hintText: hint,
    errorText: _submitted ? error : null,
    isDense: true,
    filled: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
  );

  Widget _label(String text, {IconData? icon, double bottom = 4}) {
    final muted = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: muted),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _segmented({
    required List<(String, IconData, String)> options,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final leaf = context.palette.leaf;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final (key, icon, label) in options)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onChanged(key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: value == key
                        ? (dark ? leaf : scheme.surface)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: value == key
                        ? const [BoxShadow(color: Colors.black12, blurRadius: 2)]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 16),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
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
    );
  }

  Widget _numberField(TextEditingController c, String? error) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(),
    textAlign: TextAlign.center,
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]'))],
    style: const TextStyle(fontFamily: 'monospace'),
    decoration: _dec(error: error),
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ControlCubit>();
    final actuators = cubit.state.actuators;
    final palette = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final ar = context.isArabic;
    final metricLabels = ar ? kMetricLabelsAr : kMetricLabelsEn;
    final metrics = _deviceMetrics;
    final deviceIds = {for (final d in _sensorDevices) '${d.id}'};

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.editing != null
                          ? context.wt('control.editSchedule')
                          : context.wt('control.createSchedule'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.wt('control.close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  // Target actuator + rule name
                  _label(context.wt('control.targetActuator')),
                  DropdownButtonFormField<String>(
                    initialValue: _actuatorId,
                    isExpanded: true,
                    decoration: _dec(error: _actuatorError),
                    items: [
                      DropdownMenuItem(
                        value: '',
                        child: Text(context.wt('control.selectActuator')),
                      ),
                      for (final a in actuators)
                        DropdownMenuItem(
                          value: '${a.id}',
                          child: Text(a.name, overflow: TextOverflow.ellipsis),
                        ),
                      if (_actuatorId.isNotEmpty &&
                          !actuators.any((a) => '${a.id}' == _actuatorId))
                        DropdownMenuItem(
                          value: _actuatorId,
                          child: Text('#$_actuatorId'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _actuatorId = v ?? ''),
                  ),
                  const SizedBox(height: 16),
                  _label(context.wt('control.ruleName')),
                  TextField(
                    controller: _name,
                    decoration: _dec(
                      hint: context.wt('control.ruleNamePlaceholder'),
                      error: _nameError,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 20),

                  // Trigger type tabs
                  _segmented(
                    options: [
                      (
                        'cron',
                        Icons.event_repeat,
                        context.wt('control.timeSchedule'),
                      ),
                      (
                        'threshold',
                        Icons.monitor_heart_outlined,
                        context.wt('control.sensorTrigger'),
                      ),
                    ],
                    value: _triggerType,
                    onChanged: (v) => setState(() => _triggerType = v),
                  ),
                  const SizedBox(height: 20),

                  if (_triggerType == 'cron')
                    ..._cronFields(palette, scheme)
                  else
                    ..._thresholdFields(metrics, metricLabels, deviceIds),

                  const SizedBox(height: 20),
                  // Execution profile
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: palette.accent.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: palette.accent.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.wt('control.executionProfile'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: palette.accent,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _label(context.wt('control.action')),
                                  DropdownButtonFormField<String>(
                                    initialValue:
                                        (_action == 'on' || _action == 'off')
                                        ? _action
                                        : 'on',
                                    isExpanded: true,
                                    decoration: _dec(),
                                    items: [
                                      DropdownMenuItem(
                                        value: 'on',
                                        child: Text(
                                          context.wt('control.turnOn'),
                                        ),
                                      ),
                                      DropdownMenuItem(
                                        value: 'off',
                                        child: Text(
                                          context.wt('control.turnOff'),
                                        ),
                                      ),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => _action = v ?? 'on'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: ValidatedNumberField(
                                fieldKey: 'duration_minutes',
                                controller: _duration,
                                label: context.wt('control.runDuration'),
                                hint: '10',
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                        if (_submitted && !_durationValid)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              top: 4,
                              start: 8,
                            ),
                            child: Text(
                              context.l(
                                'Value must be greater than or equal to 1.',
                                'يجب أن تكون القيمة 1 أو أكثر.',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFFE11D48),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_saveError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _saveError!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFE11D48),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 52,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: LinearGradient(
                          colors: [palette.leaf, palette.leafSoft],
                        ),
                      ),
                      child: TextButton.icon(
                        onPressed: _saving ? null : _submit,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.save_outlined, size: 18),
                        label: Text(
                          context.wt('control.saveSchedule'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _cronFields(AppPalette palette, ColorScheme scheme) {
    final muted = scheme.onSurface.withValues(alpha: 0.6);
    return [
      // Level 1: frequency
      _label(context.wt('control.selectDays'), icon: Icons.repeat, bottom: 8),
      Row(
        children: [
          for (final freq in const ['once', 'recurring']) ...[
            if (freq == 'recurring') const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() {
                  _frequency = freq;
                  if (freq == 'once') _selectedDays = [];
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: _frequency == freq
                        ? LinearGradient(
                            colors: [palette.accent, palette.accentStrong],
                          )
                        : null,
                    color: _frequency == freq
                        ? null
                        : scheme.onSurface.withValues(alpha: 0.04),
                    border: _frequency == freq
                        ? null
                        : Border.all(
                            color: scheme.onSurface.withValues(alpha: 0.1),
                          ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        freq == 'once' ? Icons.calendar_today : Icons.repeat,
                        size: 14,
                        color: _frequency == freq ? Colors.white : muted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        freq == 'once'
                            ? context.wt('control.frequencyOnce')
                            : context.wt('control.frequencyRecurring'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _frequency == freq ? Colors.white : muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 20),
      // Level 2: days (recurring) or the "once" note
      if (_frequency == 'recurring') ...[
        _label(context.wt('control.selectDays'), bottom: 8),
        LayoutBuilder(
          builder: (context, c) {
            final w = (c.maxWidth - 3 * 8) / 4;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final day in kScheduleDays)
                  SizedBox(
                    width: w,
                    child: _dayChip(day, palette, scheme),
                  ),
              ],
            );
          },
        ),
      ] else ...[
        _label(context.wt('control.selectDate'), bottom: 8),
        Text(
          context.wt('control.frequencyOnce'),
          style: TextStyle(
            fontSize: 11,
            fontStyle: FontStyle.italic,
            color: scheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      ],
      const SizedBox(height: 20),
      // Level 3: time
      _label(context.wt('control.selectTime'), icon: Icons.schedule, bottom: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _small(context.wt('control.hour')),
                _numberField(_hour, _hourError),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 22, 12, 0),
            child: Text(
              ':',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: palette.accent,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _small(context.wt('control.minute')),
                _numberField(_minute, _minuteError),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  Widget _small(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 10,
        letterSpacing: 0.5,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
      ),
    ),
  );

  Widget _dayChip(String day, AppPalette palette, ColorScheme scheme) {
    final selected = _selectedDays.contains(day);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() {
        _selectedDays = selected
            ? _selectedDays.where((d) => d != day).toList()
            : [..._selectedDays, day];
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        constraints: const BoxConstraints(minHeight: 44),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: selected
              ? palette.leaf
              : scheme.onSurface.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
          border: selected
              ? null
              : Border.all(color: scheme.onSurface.withValues(alpha: 0.1)),
        ),
        child: Text(
          context.wt('control.day$day'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: selected
                ? Colors.white
                : scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
      ),
    );
  }

  List<Widget> _thresholdFields(
    List<String> metrics,
    Map<String, String> metricLabels,
    Set<String> deviceIds,
  ) {
    return [
      _label(context.wt('control.sourceDevice')),
      DropdownButtonFormField<String>(
        key: ValueKey('dev-$_loadingDevices-${_sensorDevices.length}'),
        initialValue: deviceIds.contains(_targetDeviceId) ? _targetDeviceId : '',
        isExpanded: true,
        decoration: _dec(error: _deviceError),
        items: [
          DropdownMenuItem(
            value: '',
            child: Text(
              _loadingDevices ? '...' : context.wt('control.selectDevice'),
            ),
          ),
          for (final d in _sensorDevices)
            DropdownMenuItem(
              value: '${d.id}',
              child: Text(d.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _loadingDevices
            ? null
            : (v) {
                setState(() => _targetDeviceId = v ?? '');
                _syncMetric();
              },
      ),
      const SizedBox(height: 16),
      _label(context.wt('control.metric')),
      DropdownButtonFormField<String>(
        key: ValueKey('metric-$_targetDeviceId-$_sensor'),
        initialValue: metrics.contains(_sensor) ? _sensor : '',
        isExpanded: true,
        decoration: _dec(error: _metricError),
        items: [
          DropdownMenuItem(
            value: '',
            child: Text(context.wt('control.selectMetric')),
          ),
          for (final m in metrics)
            DropdownMenuItem(
              value: m,
              child: Text(metricLabels[m] ?? m, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _targetDeviceId.isEmpty
            ? null
            : (v) => setState(() => _sensor = v ?? ''),
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _label(context.wt('control.operator')),
                DropdownButtonFormField<String>(
                  initialValue: kThresholdOperators.containsKey(_operator)
                      ? _operator
                      : '<',
                  isExpanded: true,
                  decoration: _dec(),
                  items: [
                    for (final e in kThresholdOperators.entries)
                      DropdownMenuItem(
                        value: e.key,
                        child: Text(
                          e.value,
                          textDirection: TextDirection.ltr,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _operator = v ?? '<'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _label(context.wt('control.threshold')),
                TextField(
                  controller: _threshold,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: _dec(hint: '40', error: _thresholdError),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }
}
