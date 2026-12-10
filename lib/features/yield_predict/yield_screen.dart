import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/config/app_themes.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../../core/validation/validation_rules.dart';
import '../../core/widgets/diagnostics_panel.dart';
import '../../core/widgets/global_context_bar.dart';
import '../../core/widgets/validated_field.dart';
import '../ai_models/ai_helpers.dart';
import 'yield_cubit.dart';

/// Web `views/YieldPredictionView.js`.
class YieldScreen extends StatelessWidget {
  const YieldScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => YieldCubit(ctx.read<ApiClient>()),
      child: const _YieldView(),
    );
  }
}

class _YieldView extends StatefulWidget {
  const _YieldView();
  @override
  State<_YieldView> createState() => _YieldViewState();
}

class _YieldViewState extends State<_YieldView> {
  // Web defaults (Crop "rice" and Rainfall 1200 have no input of their own).
  final Map<String, TextEditingController> _ctl = {
    'N': TextEditingController(text: '0'),
    'P': TextEditingController(text: '0'),
    'K': TextEditingController(text: '0'),
    'Temperature': TextEditingController(text: '25'),
    'Humidity': TextEditingController(text: '50'),
    'pH': TextEditingController(text: '6.5'),
  };
  static const _fields = [
    ('N', 'n', 'Nitrogen (N)', 'N'),
    ('P', 'p', 'Phosphorus (P)', 'P'),
    ('K', 'k', 'Potassium (K)', 'K'),
    ('Temperature', 'temp', 'Temperature °C', 'temperature'),
    ('Humidity', 'hum', 'Humidity %', 'humidity'),
    ('pH', 'ph', 'Soil pH', 'pH'),
  ];
  final _resultKey = GlobalKey();
  String? _lang;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = context.isArabic ? 'ar' : 'en';
    if (_lang != null && _lang != lang) context.read<YieldCubit>().retranslate(lang);
    _lang = lang;
  }

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// `handleAutoFill`.
  Future<void> _autoFill() async {
    final api = context.read<ApiClient>();
    final ar = context.isArabic;
    final deviceId = api.reports.selectedDeviceId;
    if (deviceId == null) {
      await showWebAlert(context, ar ? 'يرجى تحديد جهاز استشعار من لوحة القيادة أولاً' : 'Please select an IoT device from the Dashboard first');
      return;
    }
    try {
      final res = await api.get('/iot-history/$deviceId', query: {'limit': 1});
      if (!mounted) return;
      final data = res is Map ? res['data'] : null;
      if (res is Map && res['status'] == 'success' && data is List && data.isNotEmpty && data.first is Map) {
        final s = data.first as Map;
        double n(String k, double d) {
          final v = s[k];
          final x = v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
          return (x == null || x == 0) ? d : x;
        }

        setState(() {
          _ctl['N']!.text = '${n('nitrogen', 0).round()}';
          _ctl['P']!.text = '${n('phosphorus', 0).round()}';
          _ctl['K']!.text = '${n('potassium', 0).round()}';
          _ctl['Temperature']!.text = '${n('temperature', 25).round()}';
          _ctl['Humidity']!.text = '${n('humidity', 50).round()}';
          _ctl['pH']!.text = double.parse(n('ph', 6.5).toStringAsFixed(1)).toString();
        });
      } else {
        await showWebAlert(context, ar ? 'لا توجد بيانات قراءة لهذا الجهاز' : 'No live data available for this device');
      }
    } catch (_) {
      if (mounted) await showWebAlert(context, 'Error fetching sensor data');
    }
  }

  void _predict() {
    final farm = maybeFarmContext(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _resultKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), alignment: 0.05);
    });
    context.read<YieldCubit>().predict(
      inputs: {for (final e in _ctl.entries) e.key: parseNum(e.value.text) ?? 0},
      context: farm?.state.asRequestContext ?? const {},
      lang: context.isArabic ? 'ar' : 'en',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final hasFarm = maybeFarmContext(context) != null;
    return BlocBuilder<YieldCubit, YieldState>(
      builder: (context, st) {
        final cubit = context.read<YieldCubit>();
        final placeholder = !st.isStreaming && !st.isComplete && !st.hasError && !st.loading;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Row(
              children: [
                Icon(Icons.trending_up, color: p.leaf, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(wtOr(context, 'yield.title', 'Yield Prediction Model'),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              wtOr(context, 'yield.yieldSubtitle',
                  'Estimate total crop harvest volume (kg/acre) utilizing environmental ML analytics.'),
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            if (hasFarm) ...[const GlobalContextBar(), const SizedBox(height: 16)],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.monitor_heart_outlined, size: 20, color: p.leaf),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(wtOr(context, 'yield.env', 'Soil & Environmental Telemetry'),
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: _autoFill,
                          style: TextButton.styleFrom(
                            foregroundColor: p.leaf,
                            backgroundColor: p.leaf.withValues(alpha: 0.1),
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.refresh, size: 14),
                          label: Text(wtOr(context, 'yield.autoFill', 'Sync IoT Data'),
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(builder: (context, c) {
                      final w = (c.maxWidth - 12) / 2;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final (key, label, fallback, rule) in _fields)
                            SizedBox(
                              width: w,
                              child: ValidatedNumberField(
                                fieldKey: rule,
                                controller: _ctl[key]!,
                                label: wtOr(context, 'yield.inputs.$label', fallback),
                              ),
                            ),
                        ],
                      );
                    }),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: st.loading ? null : _predict,
                      style: FilledButton.styleFrom(
                        backgroundColor: p.accent,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: st.loading
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.trending_up),
                      label: Text(
                        st.loading
                            ? '${wtOr(context, 'yield.predictBtn', 'Computing')}...'
                            : wtOr(context, 'yield.predictBtn', 'Calculate Prediction'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            KeyedSubtree(
              key: _resultKey,
              child: placeholder
                  ? Card(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 44,
                              backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                              child: Icon(Icons.trending_up, size: 40, color: scheme.outline),
                            ),
                            const SizedBox(height: 16),
                            Text(wtOr(context, 'yield.ready', 'Awaiting Inputs'),
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),
                            Text(
                              wtOr(context, 'yield.readyDesc',
                                  'Provide field configuration and sensor data to generate a yield forecast.'),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    )
                  : DiagnosticsPanel(
                      isStreaming: st.isStreaming,
                      streamContent: st.stream,
                      thinkingContent: st.thinking,
                      isThinking: st.isThinking,
                      isComplete: st.isComplete,
                      hasError: st.hasError,
                      errorMessage: st.errorMessage,
                      onRetry: _predict,
                      onNewAnalysis: cubit.resetAnalysis,
                    ),
            ),
          ],
        );
      },
    );
  }
}
