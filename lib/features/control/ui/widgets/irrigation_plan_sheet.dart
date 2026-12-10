import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/config/app_themes.dart';
import '../../../../core/context/farm_context.dart' show ContextOptions;
import '../../../../core/localization/web_t.dart';
import '../../../../core/network/app_events.dart';
import '../../../../core/validation/validation_rules.dart' show parseNum;
import '../../bloc/control_cubit.dart';
import '../../data/control_models.dart';
import 'schedule_item.dart' show jsNum;

/// Opens the FAO-56 irrigation planner (web `IrrigationPlanModal`).
Future<void> openIrrigationPlan(BuildContext context) {
  final cubit = context.read<ControlCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (_) =>
        BlocProvider.value(value: cubit, child: const IrrigationPlanSheet()),
  );
}

/// Inline strings of the web component (`TXT`).
class _T {
  const _T(this.ar);
  final bool ar;
  String get title =>
      ar ? 'خطة ري ذكية بالبخر-نتح (ET₀)' : 'Smart irrigation plan (ET₀)';
  String get intro => ar
      ? 'نحسب احتياج المحصول من بيانات الطقس للأسبوع الجاي ونحوّلها لمواعيد ومدة تشغيل للمضخة.'
      : "We compute crop water need from next week's weather and turn it into pump times and run length.";
  String get farm => ar ? 'المزرعة' : 'Farm';
  String get crop => ar ? 'المحصول' : 'Crop';
  String get stage => ar ? 'مرحلة النمو' : 'Growth stage';
  Map<String, String> get stages => ar
      ? const {
          'initial': 'بداية (شتلة/إنبات)',
          'mid': 'منتصف الموسم (أقصى نمو)',
          'late': 'نهاية الموسم',
        }
      : const {
          'initial': 'Initial (seedling)',
          'mid': 'Mid-season (peak)',
          'late': 'Late season',
        };
  String get area => ar ? 'المساحة (فدان)' : 'Area (feddan)';
  String get system => ar ? 'طريقة الري' : 'Irrigation system';
  Map<String, String> get systems => ar
      ? const {
          'drip': 'تنقيط',
          'sprinkler': 'رش',
          'pivot': 'رش محوري',
          'flood': 'غمر',
        }
      : const {
          'drip': 'Drip',
          'sprinkler': 'Sprinkler',
          'pivot': 'Center pivot',
          'flood': 'Flood',
        };
  String get soil => ar ? 'نوع التربة' : 'Soil type';
  String get flow => ar ? 'تصرف المضخة (م³/ساعة)' : 'Pump flow (m³/h)';
  String get start => ar ? 'ساعة التشغيل' : 'Start time';
  String get calc => ar ? 'احسب الخطة' : 'Calculate plan';
  String get none => ar ? '— اختياري —' : '— optional —';
  String get day => ar ? 'اليوم' : 'Day';
  String get et0 => ar ? 'ET₀ مم' : 'ET₀ mm';
  String get etc => ar ? 'احتياج مم' : 'Need mm';
  String get rain => ar ? 'مطر مم' : 'Rain mm';
  String get m3 => ar ? 'م³' : 'm³';
  String get perIrr => ar ? 'كمية الرية' : 'Per irrigation';
  String get every => ar ? 'كل' : 'every';
  String get days => ar ? 'يوم' : 'days';
  String get daily => ar ? 'يومياً' : 'daily';
  String get run => ar ? 'مدة التشغيل' : 'Run time';
  String get min => ar ? 'دقيقة' : 'min';
  String get actuator => ar ? 'المضخة/المحبس' : 'Pump / valve';
  String get create =>
      ar ? 'أنشئ جدول الري تلقائياً' : 'Create the irrigation schedule';
  String get created => ar ? 'تم إنشاء الجدول ✓' : 'Schedule created ✓';
  String get estimated => ar
      ? 'تقدير شهري (خدمة الطقس غير متاحة الآن)'
      : 'Monthly estimate (weather service unavailable)';
  String get howTitle => ar ? 'إزاي بنحسبها؟' : 'How is it computed?';
  String get how => ar
      ? 'ET₀ = البخر-نتح المرجعي من الطقس. احتياج المحصول = ET₀ × Kc (حسب المحصول والمرحلة) − المطر الفعّال، ثم نقسم على كفاءة الري.'
      : 'ET₀ = reference evapotranspiration from weather. Crop need = ET₀ × Kc (crop and stage) − effective rain, divided by irrigation efficiency.';
  String get needFlow => ar
      ? 'أدخل تصرف المضخة عشان نحسب مدة التشغيل.'
      : 'Enter the pump flow to get the run time.';
  String get noActuators => ar
      ? 'أضف مضخة أو محبس من لوحة التحكم الأول.'
      : 'Add a pump or valve in the control panel first.';
  String get close => ar ? 'إغلاق' : 'Close';
}

const _weekdaysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _weekdaysAr = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

class IrrigationPlanSheet extends StatefulWidget {
  const IrrigationPlanSheet({super.key});

  @override
  State<IrrigationPlanSheet> createState() => _IrrigationPlanSheetState();
}

class _IrrigationPlanSheetState extends State<IrrigationPlanSheet> {
  List<Map<String, dynamic>> _farms = const [];
  String _farmId = '';
  String _crop = '';
  String _stage = 'mid';
  final _area = TextEditingController(text: '1');
  String _system = 'drip';
  String _soil = '';
  final _flow = TextEditingController();
  String _startTime = '06:00';

  Map<String, dynamic>? _plan;
  bool _busy = false;
  String _error = '';
  String _actuatorId = '';
  bool _created = false;
  ContextOptions? _options;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<ControlCubit>();
    final acts = cubit.state.actuators;
    if (acts.isNotEmpty) _actuatorId = '${acts.first.id}';
    ContextOptions.load(cubit.repo.api).then((o) {
      if (mounted) setState(() => _options = o);
    });
    cubit.repo.contextMe().then((ctx) {
      if (!mounted) return;
      final farms = (ctx['farms'] is List)
          ? (ctx['farms'] as List).whereType<Map>().map(asMap).toList()
          : <Map<String, dynamic>>[];
      final eff = asMap(ctx['effective']);
      final target = ctx['default_farm_id'] ?? eff['farm_id'];
      Map<String, dynamic>? farm;
      for (final f in farms) {
        if (target != null && toInt(f['id']) == toInt(target)) farm = f;
      }
      farm ??= farms.isNotEmpty ? farms.first : null;
      final farmCtx = asMap(farm?['context']);
      setState(() {
        _farms = farms;
        _farmId = farm != null ? '${farm['id']}' : '';
        final crop = _str(eff['cropType']) ?? _str(farmCtx['cropType']);
        if (crop != null) _crop = crop;
        final irr = _str(eff['irrigationType']);
        if (irr != null &&
            const ['drip', 'sprinkler', 'pivot', 'flood'].contains(irr)) {
          _system = irr;
        }
        final soil = _str(eff['soilType']);
        if (soil != null) _soil = soil;
      });
    }).catchError((_) {});
  }

  static String? _str(dynamic v) =>
      (v == null || '$v'.isEmpty) ? null : '$v';

  @override
  void dispose() {
    _area.dispose();
    _flow.dispose();
    super.dispose();
  }

  String get _lang => context.isArabic ? 'ar' : 'en';

  Future<void> _calc() async {
    setState(() {
      _busy = true;
      _error = '';
      _created = false;
    });
    try {
      final area = parseNum(_area.text);
      final flow = _flow.text.trim().isEmpty ? null : parseNum(_flow.text);
      final body = <String, dynamic>{
        'farm_id': _farmId.isNotEmpty ? int.tryParse(_farmId) : null,
        'crop': _crop.isNotEmpty ? _crop : 'other',
        'stage': _stage,
        'area_feddan': (area == null || area == 0)
            ? 1
            : (area < 0.01 ? 0.01 : area),
        'system': _system,
        'soil_type': _soil.isNotEmpty ? _soil : null,
        'flow_rate_m3h': flow,
        'start_time': _startTime.isNotEmpty ? _startTime : '06:00',
        'lang': _lang,
      };
      final plan = await context.read<ControlCubit>().repo.irrigationPlan(
        body,
      );
      if (mounted) setState(() => _plan = plan);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createSchedule() async {
    final plan = _plan;
    if (plan == null || _actuatorId.isEmpty) return;
    final cubit = context.read<ControlCubit>();
    final ar = context.isArabic;
    final cropLabel = _options?.group('crops', _lang)[_crop] ?? _crop;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await cubit.repo.createSchedule({
        'farm_id': _farmId.isNotEmpty ? int.tryParse(_farmId) : null,
        'actuator_id': int.tryParse(_actuatorId),
        'schedule_name': ar
            ? 'ري ذكي ET₀ - $cropLabel'
            : 'Smart ET₀ irrigation - $cropLabel',
        'trigger_type': 'cron',
        'cron_expression': asMap(plan['schedule'])['cron_expression'],
        'action_payload': {
          'action': 'on',
          'duration_minutes': _truthy(plan['run_minutes'])
              ? plan['run_minutes']
              : 30,
        },
        'is_active': true,
        'ai_explanation': plan['summary'],
      }, withUser: false);
      if (!mounted) return;
      setState(() => _created = true);
      AppEvents.emit(const AutomationChanged());
      cubit.fetchSchedules(); // onCreated
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static bool _truthy(dynamic v) =>
      v != null && v != false && v != 0 && v != '';

  String _fmtDay(dynamic iso) {
    final d = iso == null ? null : DateTime.tryParse('$iso');
    if (d == null) return '—';
    final names = context.isArabic ? _weekdaysAr : _weekdaysEn;
    return '${names[d.weekday - 1]} ${d.day}';
  }

  Future<void> _pickTime() async {
    final parts = _startTime.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.first) ?? 6,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    final t = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t != null && mounted) {
      setState(
        () => _startTime =
            '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}',
      );
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────
  InputDecoration get _dec => InputDecoration(
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
  );

  Widget _field(String label, Widget child) {
    final muted = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: muted,
          ),
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }

  Widget _select(
    String value,
    Map<String, String> options,
    ValueChanged<String> onChanged, {
    String? emptyLabel,
  }) {
    final items = <DropdownMenuItem<String>>[
      if (emptyLabel != null)
        DropdownMenuItem(value: '', child: Text(emptyLabel)),
      for (final e in options.entries)
        DropdownMenuItem(
          value: e.key,
          child: Text(e.value, overflow: TextOverflow.ellipsis),
        ),
    ];
    if (!items.any((i) => i.value == value)) {
      items.add(DropdownMenuItem(value: value, child: Text(value)));
    }
    return DropdownButtonFormField<String>(
      key: ValueKey('$value-${options.length}'),
      initialValue: value,
      isExpanded: true,
      decoration: _dec,
      items: items,
      onChanged: (v) => onChanged(v ?? ''),
    );
  }

  Widget _numberInput(TextEditingController c) => TextField(
    controller: c,
    textDirection: TextDirection.ltr,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹.,٫]')),
    ],
    decoration: _dec,
  );

  @override
  Widget build(BuildContext context) {
    final tx = _T(context.isArabic);
    final palette = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final crops = _options?.group('crops', _lang) ?? const <String, String>{};
    final soils =
        _options?.group('soilTypes', _lang) ?? const <String, String>{};
    final actuators = context.read<ControlCubit>().state.actuators;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.all(16),
              color: palette.night,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.water_drop_outlined,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tx.intro,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tx.close,
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.1),
                    ),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(16),
                children: [
                  _field(
                    tx.farm,
                    _select(
                      _farmId,
                      {
                        for (final f in _farms)
                          '${f['id']}': '${f['name'] ?? ''}',
                      },
                      (v) => setState(() => _farmId = v),
                      emptyLabel: tx.none,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _field(
                          tx.crop,
                          _select(
                            _crop,
                            crops,
                            (v) => setState(() => _crop = v),
                            emptyLabel: tx.none,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _field(
                          tx.stage,
                          _select(
                            _stage,
                            tx.stages,
                            (v) => setState(() => _stage = v),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _field(tx.area, _numberInput(_area))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _field(
                          tx.system,
                          _select(
                            _system,
                            tx.systems,
                            (v) => setState(() => _system = v),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _field(
                          tx.soil,
                          _select(
                            _soil,
                            soils,
                            (v) => setState(() => _soil = v),
                            emptyLabel: tx.none,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: _field(tx.flow, _numberInput(_flow))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _field(
                    tx.start,
                    InkWell(
                      onTap: _pickTime,
                      borderRadius: BorderRadius.circular(12),
                      child: InputDecorator(
                        decoration: _dec.copyWith(
                          suffixIcon: const Icon(Icons.access_time, size: 18),
                        ),
                        child: Text(
                          _startTime,
                          textDirection: TextDirection.ltr,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _calc,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _busy && _plan == null
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.calculate_outlined, size: 18),
                      label: Text(
                        tx.calc,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFFF43F5E),
                      ),
                    ),
                  ],
                  if (_plan != null) ..._result(_plan!, tx, palette, scheme, actuators),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _result(
    Map<String, dynamic> plan,
    _T tx,
    AppPalette palette,
    ColorScheme scheme,
    List<Actuator> actuators,
  ) {
    final days = (plan['days'] is List)
        ? (plan['days'] as List).whereType<Map>().map(asMap).toList()
        : <Map<String, dynamic>>[];
    final estimated = days.isNotEmpty && _truthy(days.first['estimated']);
    final run = plan['run_minutes'];
    final interval = plan['interval_days'];
    const amber = Color(0xFFD97706);
    final muted = scheme.onSurface.withValues(alpha: 0.55);
    final eff = toDouble(plan['efficiency']) ?? 0;

    return [
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: _Stat(
              icon: Icons.water_drop_outlined,
              label: tx.perIrr,
              value: '${jsNum(plan['per_irrigation_m3'])} ${tx.m3}',
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Stat(
              icon: Icons.event_available_outlined,
              label: tx.every,
              value: (interval == 1)
                  ? tx.daily
                  : '${jsNum(interval)} ${tx.days}',
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Stat(
              icon: Icons.wb_sunny_outlined,
              label: tx.run,
              value: _truthy(run) ? '${jsNum(run)} ${tx.min}' : '—',
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: palette.leaf.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text.rich(
          TextSpan(
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: Icon(Icons.spa_outlined, size: 16, color: palette.leaf),
                ),
              ),
              TextSpan(text: '${plan['summary'] ?? ''}'),
            ],
          ),
          style: TextStyle(fontSize: 13.5, height: 1.6, color: palette.leafStrong),
        ),
      ),
      if (estimated) ...[
        const SizedBox(height: 8),
        Text(tx.estimated, style: const TextStyle(fontSize: 12, color: amber)),
      ],
      if (!_truthy(run)) ...[
        const SizedBox(height: 8),
        Text(tx.needFlow, style: const TextStyle(fontSize: 12, color: amber)),
      ],
      if (!estimated) ...[
        const SizedBox(height: 12),
        _daysTable(days, tx, scheme),
      ],
      const SizedBox(height: 8),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          dense: true,
          leading: Icon(Icons.info_outline, size: 14, color: muted),
          title: Text(
            tx.howTitle,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: muted,
            ),
          ),
          children: [
            Text(
              '${tx.how} \u2066Kc = ${jsNum(plan['kc'])}\u2069, '
              '\u2066η = ${(eff * 100).round()}%\u2069',
              style: TextStyle(fontSize: 12, height: 1.6, color: muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      if (actuators.isEmpty)
        Text(tx.noActuators, style: const TextStyle(fontSize: 12, color: amber))
      else ...[
        _field(
          tx.actuator,
          _select(
            _actuatorId,
            {for (final a in actuators) '${a.id}': a.name},
            (v) => setState(() => _actuatorId = v),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 46,
          child: FilledButton.icon(
            onPressed: (_busy || _created) ? null : _createSchedule,
            style: FilledButton.styleFrom(
              backgroundColor: _created ? const Color(0xFF10B981) : palette.night,
              disabledBackgroundColor: _created
                  ? const Color(0xFF10B981)
                  : palette.night.withValues(alpha: 0.8),
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.edit_calendar_outlined, size: 16),
            label: Text(
              _created ? tx.created : tx.create,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
      const SizedBox(height: 8),
    ];
  }

  Widget _daysTable(List<Map<String, dynamic>> days, _T tx, ColorScheme scheme) {
    final border = scheme.onSurface.withValues(alpha: 0.1);
    TextStyle mono({bool bold = false, Color? color}) => TextStyle(
      fontSize: 12,
      fontFamily: 'monospace',
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      color: color,
    );
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: child,
    );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: MediaQuery.sizeOf(context).width - 34,
          ),
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder(horizontalInside: BorderSide(color: border)),
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: 0.05),
                ),
                children: [
                  for (final h in [tx.day, tx.et0, tx.etc, tx.rain, tx.m3])
                    cell(
                      Text(
                        h,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              for (final d in days)
                TableRow(
                  children: [
                    cell(
                      Text(
                        _fmtDay(d['date']),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    cell(Text(jsNum(d['et0']), style: mono())),
                    cell(Text(jsNum(d['etc']), style: mono())),
                    cell(
                      (toDouble(d['rain']) ?? 0) > 0
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.cloudy_snowing,
                                  size: 11,
                                  color: Color(0xFF0284C7),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  jsNum(d['rain']),
                                  style: mono(color: const Color(0xFF0284C7)),
                                ),
                              ],
                            )
                          : Text('0', style: mono()),
                    ),
                    cell(Text(jsNum(d['m3']), style: mono(bold: true))),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.white.withValues(alpha: 0.05)
            : palette.sand,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: palette.accent),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSurface.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}
