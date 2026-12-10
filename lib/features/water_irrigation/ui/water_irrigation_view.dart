import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../../core/config/app_colors.dart';
import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';
import '../bloc/water_cubit.dart';
import '../data/water_models.dart';
import 'widgets/forecast_chart_sheet.dart';
import 'widgets/gauge_chart.dart';
import 'widgets/gps_map_dialog.dart';

/// Port of the web `views/WaterIrrigationView.js` ("Advanced Smart Irrigation").
class WaterIrrigationView extends StatefulWidget {
  const WaterIrrigationView({super.key});

  @override
  State<WaterIrrigationView> createState() => _WaterIrrigationViewState();
}

class _WaterIrrigationViewState extends State<WaterIrrigationView> {
  static const _textKeys = [
    't_min', 't_max', 't_mean', 'rainfall', 'wind_speed', 'kc', 'water_ec', 'soil_ec', 'crop_tolerance_ec', 'soil_moisture',
  ];
  late final Map<String, TextEditingController> _ctrl;
  StreamSubscription<WaterAlert>? _alertSub;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<WaterCubit>();
    _ctrl = {for (final k in _textKeys) k: TextEditingController(text: cubit.state.f(k))};
    _alertSub = cubit.alerts.listen((a) {
      if (!mounted) return;
      final msg = switch (a) {
        WaterAlert.selectLocationFirst => context.l('Please select location on map first', 'يرجى تحديد الموقع على الخريطة أولاً'),
        WaterAlert.weatherFailed => context.l('Failed to fetch weather data', 'فشل في جلب بيانات الطقس'),
      };
      showWaterAlert(context, msg);
    });
  }

  @override
  void dispose() {
    _alertSub?.cancel();
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncControllers(WaterState s) {
    for (final k in _textKeys) {
      final v = s.f(k);
      if (_ctrl[k]!.text != v) _ctrl[k]!.text = v;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<WaterCubit, WaterState>(
      listenWhen: (a, b) => a.formRev != b.formRev,
      listener: (_, s) => _syncControllers(s),
      child: BlocBuilder<WaterCubit, WaterState>(
        builder: (context, s) => ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
          children: [
            _header(context),
            const SizedBox(height: 16),
            _farmCard(context, s),
            const SizedBox(height: 16),
            _paramsCard(context, s),
            const SizedBox(height: 16),
            _resultsCard(context, s),
          ],
        ),
      ),
    );
  }

  // ── Shared pieces ────────────────────────────────────────────────────────
  BoxDecoration _card(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: scheme.surface.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
    );
  }

  Widget _icon(BuildContext context, IconData icon) => Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(icon, size: 30, color: context.palette.accent),
      );

  InputDecoration _deco(BuildContext context, String label) => InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  Widget _num(BuildContext context, String key, String label) => TextField(
        controller: _ctrl[key],
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: _deco(context, label),
        onChanged: (v) => context.read<WaterCubit>().setField(key, v),
      );

  Widget _dropdown<T>(BuildContext context, {
    required String label,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    final valid = value != null && items.any((i) => i.value == value);
    return DropdownButtonFormField<T>(
      key: ValueKey('$label-$value-${items.length}'),
      initialValue: valid ? value : null,
      isExpanded: true,
      decoration: _deco(context, label),
      items: items,
      onChanged: onChanged,
    );
  }

  // ── Header ───────────────────────────────────────────────────────────────
  Widget _header(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        _icon(context, Icons.water_drop_outlined),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.l('Advanced Smart Irrigation', 'نظام الري الذكي المتقدم'),
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(context.l('Precise Climate & Soil Analysis', 'تحليل دقيق للمناخ والتربة'),
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          ]),
        ),
      ]),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        onPressed: () => showGpsMapDialog(context),
        icon: Icon(Icons.public, color: p.accent),
        label: Text(context.l('Weather via Map', 'الطقس عبر الخريطة (GPS)'), style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    ]);
  }

  // ── Smart Farm Connection ───────────────────────────────────────────────
  Widget _farmCard(BuildContext context, WaterState s) {
    final p = context.palette;
    final cubit = context.read<WaterCubit>();
    final farm = s.activeFarm;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _icon(context, Icons.bolt),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.l('Smart Farm Connection', 'الربط الذكي بالمزرعة'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text(context.l('Select your farm and let AI do the rest', 'اختر مزرعتك ودع الذكاء الاصطناعي يقوم بالباقي'),
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        if (s.contextLoading)
          const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
        else ...[
          _dropdown<String>(
            context,
            label: context.l('Farm', 'المزرعة'),
            value: s.selectedFarm,
            items: [for (final f in s.farms) DropdownMenuItem(value: f.id, child: Text(f.name, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => cubit.selectFarm(v ?? ''),
          ),
          const SizedBox(height: 12),
          _dropdown<String>(
            context,
            label: context.l('IoT Sensor', 'جهاز الحساس'),
            value: s.selectedDevice,
            items: [
              DropdownMenuItem(value: '', child: Text(context.l('No Sensor', 'بدون ربط حساس'))),
              for (final d in farm?.devices ?? const <WaterDevice>[])
                DropdownMenuItem(value: d.id, child: Text(d.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => cubit.selectDevice(v ?? ''),
          ),
          const SizedBox(height: 12),
          _dropdown<String>(
            context,
            label: context.l('Planted Crop', 'المحصول المزروع'),
            value: s.selectedCrop,
            items: [
              DropdownMenuItem(value: '', child: Text(context.l('Manual Entry', 'إدخال يدوي'))),
              for (final c in farm?.crops ?? const <WaterCrop>[])
                DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => cubit.selectCrop(v ?? ''),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: cubit.autoFill,
          icon: const Icon(Icons.monitor_heart_outlined),
          label: Text(context.l('Analyze Farm & Prepare Data', 'تحليل المزرعة و تجهيز البيانات'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        ),
      ]),
    );
  }

  // ── Technical Parameters (collapsible) ──────────────────────────────────
  Widget _paramsCard(BuildContext context, WaterState s) {
    final p = context.palette;
    final cubit = context.read<WaterCubit>();
    final isAr = context.isArabic;
    const gap = SizedBox(width: 8);
    return Container(
      decoration: _card(context),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: cubit.toggleManualParams,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              _icon(context, Icons.calculate_outlined),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.l('Technical Parameters', 'البيانات الفنية و المعاملات'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.info)),
                  Text(context.l('For advanced users or manual input', 'للمستخدمين المتقدمين أو الإدخال اليدوي'),
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                ]),
              ),
              Icon(s.showManualParams ? Icons.expand_less : Icons.expand_more, color: p.accent),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          child: !s.showManualParams
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.leaf.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: p.leaf.withValues(alpha: 0.35)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Icon(Icons.eco_outlined, size: 16, color: p.leaf),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(context.l('FAO Crop Database (Optional)', 'قاعدة بيانات FAO (اختياري)'),
                                style: TextStyle(fontWeight: FontWeight.bold, color: p.leaf)),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          key: ValueKey('fao-${s.faoCropId}-$isAr'),
                          initialValue: s.faoCropId,
                          isExpanded: true,
                          decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                          items: [
                            DropdownMenuItem(value: '', child: Text(context.l('Select a crop to auto-fill...', 'اختر محصولاً لملء المعاملات...'))),
                            for (final c in faoCrops)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text('${isAr ? c.nameAr : c.nameEn} (Kc: ${jsNum(c.kc)}, EC: ${jsNum(c.toleranceEc)})',
                                    overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (v) => cubit.selectFaoCrop(v ?? '', isAr: isAr),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(child: _num(context, 't_min', context.l('Min Temp', 'الحرارة الصغرى'))),
                      gap,
                      Expanded(child: _num(context, 't_max', context.l('Max Temp', 'الحرارة العظمى'))),
                      gap,
                      Expanded(child: _num(context, 't_mean', context.l('Mean', 'المتوسط'))),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: _num(context, 'rainfall', context.l('Rainfall', 'الأمطار (mm)'))),
                      gap,
                      Expanded(child: _num(context, 'wind_speed', context.l('Wind', 'الرياح'))),
                      gap,
                      Expanded(child: _num(context, 'kc', context.l('Crop Kc', 'معامل النبات (Kc)'))),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: _dropdown<String>(
                          context,
                          label: context.l('Soil Type', 'نوع التربة'),
                          value: s.f('soil_type'),
                          items: [
                            DropdownMenuItem(value: 'رملية', child: Text(context.l('Sandy', 'رملية'))),
                            DropdownMenuItem(value: 'طينية', child: Text(context.l('Clay', 'طينية'))),
                            DropdownMenuItem(value: 'طميية', child: Text(context.l('Loam', 'طميية'))),
                          ],
                          onChanged: (v) => cubit.setField('soil_type', v ?? 'رملية'),
                        ),
                      ),
                      gap,
                      Expanded(
                        child: _dropdown<String>(
                          context,
                          label: context.l('Irrigation Eff.', 'كفاءة الري'),
                          value: s.f('irrigation_efficiency'),
                          items: [
                            DropdownMenuItem(value: '0.9', child: Text(context.l('Drip (90%)', 'تنقيط (90%)'))),
                            DropdownMenuItem(value: '0.75', child: Text(context.l('Sprinkler (75%)', 'رش (75%)'))),
                            DropdownMenuItem(value: '0.6', child: Text(context.l('Surface (60%)', 'غمر (60%)'))),
                          ],
                          onChanged: (v) => cubit.setField('irrigation_efficiency', v ?? '0.9'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: _num(context, 'water_ec', context.l('Water EC', 'ملوحة الماء'))),
                      gap,
                      Expanded(child: _num(context, 'soil_ec', context.l('Soil EC', 'ملوحة التربة'))),
                      gap,
                      Expanded(child: _num(context, 'crop_tolerance_ec', context.l('Crop Tol.', 'تحمل النبات'))),
                    ]),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _ctrl['soil_moisture'],
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      decoration: _deco(context, context.l('Current Soil Moisture (%)', 'رطوبة التربة الحالية (%)')).copyWith(
                        suffixIcon: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                          child: Chip(
                            label: Text(context.l('Optional', 'اختياري'), style: const TextStyle(fontSize: 10)),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      onChanged: (v) => cubit.setField('soil_moisture', v),
                    ),
                  ]),
                ),
        ),
      ]),
    );
  }

  // ── Results ──────────────────────────────────────────────────────────────
  Widget _resultsCard(BuildContext context, WaterState s) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final cubit = context.read<WaterCubit>();
    final lang = context.isArabic ? 'ar' : 'en';
    final fmt = NumberFormat('#,##0', 'en_US');
    final best = s.bestDay;
    final result = s.result;
    final errorText = s.error == null
        ? null
        : (s.error == waterCalcFailed ? context.l('Failed to calculate water', 'فشل في حساب كمية المياه') : s.error!);

    Widget tile({required Widget child, Color? color, Color? border}) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color ?? scheme.onSurface.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border ?? scheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: child,
        );

    Widget gauge(String title, double value, String unit, double g, double y, double r) => tile(
          child: Column(children: [
            Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            GaugeChart(value: value, unit: unit, green: g, yellow: y, red: r),
          ]),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _icon(context, Icons.map_outlined),
          const SizedBox(width: 10),
          Expanded(
            child: Text(context.l('Final Calculation Results', 'نتيجة الحساب النهائية'),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          ),
        ]),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: s.loading ? null : cubit.calculate,
          icon: s.loading
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : const Icon(Icons.calculate),
          label: Text(context.l('Calculate Smart Irrigation', 'حساب المياه بالذكاء الاصطناعي'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        ),
        if (errorText != null) ...[
          const SizedBox(height: 12),
          Text(errorText, textAlign: TextAlign.center, style: TextStyle(color: scheme.error, fontSize: 13, fontWeight: FontWeight.w500)),
        ],
        const SizedBox(height: 16),
        if (best != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.leaf.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.leaf.withValues(alpha: 0.3)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.schedule, size: 26, color: p.leaf),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(context.l('Best Day to Irrigate (AI Forecast)', 'أفضل يوم للري (الذكاء الاصطناعي - 5 أيام)'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ]),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: p.leaf.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.leaf.withValues(alpha: 0.3)),
                  ),
                  child: Text(best.date, style: TextStyle(fontWeight: FontWeight.bold, color: p.leaf)),
                ),
              ),
              const SizedBox(height: 12),
              tile(
                child: Text(
                  context.l(
                    'Based on the 5-day forecast, ${best.date} is optimal. Expected wind: ${jsNum(best.windSpeed)} km/h, Rain: ${jsNum(best.rainfall)} mm.',
                    'بناءً على تحليل الطقس للأيام الخمسة القادمة، يوم ${best.date} هو الأنسب للري. سرعة الرياح ستكون متوقعة بحوالي ${jsNum(best.windSpeed)} كم/س، وكمية الأمطار ${jsNum(best.rainfall)} مم.',
                  ),
                  style: const TextStyle(fontSize: 13, height: 1.5, fontWeight: FontWeight.w500),
                ),
              ),
              if (best.windSpeed > 15) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: scheme.error.withValues(alpha: 0.4)),
                  ),
                  child: Row(children: [
                    Icon(Icons.air, color: scheme.error),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.l('Warning: High wind expected, avoid sprinkler irrigation.',
                            'تحذير: الرياح نشطة في هذا اليوم، يرجى الري بالتنقيط أو تأجيل الري السطحي/الرش لتجنب الفقد.'),
                        style: TextStyle(color: scheme.onErrorContainer, fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: tile(
                    child: Column(children: [
                      Text(context.l('Water Required', 'المياه المطلوبة'), style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: fmt.format(best.result.litersPerFaddan), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                          TextSpan(text: ' ${context.l('L/Faddan', 'لتر/فدان')}', style: const TextStyle(fontSize: 11)),
                        ]),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.cyan),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: tile(
                    child: Column(children: [
                      Text(context.l('Expected ETo', 'التبخر المتوقع'), style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: jsNum(best.result.etoMmDay), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                          const TextSpan(text: ' mm', style: TextStyle(fontSize: 11)),
                        ]),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.info),
                      ),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: p.leaf,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => showForecastChartSheet(context, s.forecastResults!, best.date),
                icon: const Icon(Icons.bar_chart),
                label: Text(context.l('View 5-Day Smart Irrigation Comparison', 'عرض مقارنة الأيام الـ 5 والتحليل الذكي'),
                    textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
          const SizedBox(height: 16),
        ],
        if (result != null) ...[
          tile(
            child: Column(children: [
              Text(context.l('Total Water Required', 'إجمالي المياه المطلوبة'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              Text(fmt.format(result.litersPerFaddan),
                  style: TextStyle(fontSize: 38, fontWeight: FontWeight.w900, color: p.accent, fontFamily: 'monospace')),
              Text(context.l('Liters / Faddan', 'لتر / فدان'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.info)),
            ]),
          ),
          const SizedBox(height: 14),
          gauge(context.l('Ref Evapo (ETo)', 'البخر المرجعي (ETo)'), result.etoMmDay, 'mm', 3, 7, 12),
          const SizedBox(height: 10),
          gauge(context.l('Crop Evapo (ETc)', 'استهلاك المحصول (ETc)'), result.etcMmDay, 'mm', 4, 8, 15),
          const SizedBox(height: 10),
          gauge(context.l('Leaching Req.', 'احتياج الغسيل (LR)'),
              double.parse((result.leachingFraction * 100).toStringAsFixed(1)), '%', 10, 25, 50),
          const SizedBox(height: 14),
          tile(
            color: AppColors.info.withValues(alpha: 0.1),
            border: AppColors.info.withValues(alpha: 0.25),
            child: Row(children: [
              Icon(Icons.schedule, size: 28, color: p.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.l('Optimal Irrigation Time:', 'الوقت المثالي للري:'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.info)),
                  const SizedBox(height: 4),
                  Text(result.optimalTimeFor(lang), style: const TextStyle(fontWeight: FontWeight.w500)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          tile(
            color: p.leaf.withValues(alpha: 0.1),
            border: p.leaf.withValues(alpha: 0.25),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.eco_outlined, size: 28, color: p.leaf),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.l('AI Recommendation:', 'توصية النظام (AI):'),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: p.leafStrong)),
                  const SizedBox(height: 4),
                  Text(result.recommendationFor(lang), style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13, height: 1.5)),
                ]),
              ),
            ]),
          ),
        ] else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Column(children: [
              Icon(Icons.memory, size: 56, color: scheme.outline),
              const SizedBox(height: 18),
              Text(context.l('Waiting for calculation signal...', 'النظام بانتظار إشارة البدء...'),
                  textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              Text(context.l('Click the calculate button above to see results here', 'اضغط على زر الحساب بالأعلى لترى النتائج هنا'),
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: scheme.outline)),
            ]),
          ),
      ]),
    );
  }
}
