import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/config/app_themes.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../../core/validation/validation_rules.dart';
import '../../core/widgets/diagnostics_panel.dart';
import '../../core/widgets/global_context_bar.dart';
import '../../core/widgets/image_pick_sheet.dart';
import '../../core/widgets/validated_field.dart';
import '../ai_models/ai_helpers.dart';
import 'crop_advisor_cubit.dart';

/// Web `views/CropRecommendView.js`.
class CropAdvisorScreen extends StatelessWidget {
  const CropAdvisorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => CropAdvisorCubit(ctx.read<ApiClient>()),
      child: const _CropView(),
    );
  }
}

class _CropView extends StatefulWidget {
  const _CropView();
  @override
  State<_CropView> createState() => _CropViewState();
}

class _CropViewState extends State<_CropView> {
  // Web defaults: N/P/K 0, temp 25, hum 50, ph 6.5.
  final Map<String, TextEditingController> _ctl = {
    'N': TextEditingController(text: '0'),
    'P': TextEditingController(text: '0'),
    'K': TextEditingController(text: '0'),
    'temp': TextEditingController(text: '25'),
    'hum': TextEditingController(text: '50'),
    'ph': TextEditingController(text: '6.5'),
  };
  static const _labelKeys = {'N': 'n', 'P': 'p', 'K': 'k', 'temp': 'temp', 'hum': 'hum', 'ph': 'ph'};
  final _resultKey = GlobalKey();
  Uint8List? _soilBytes;
  String? _lang;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = context.isArabic ? 'ar' : 'en';
    if (_lang != null && _lang != lang) context.read<CropAdvisorCubit>().retranslate(lang);
    _lang = lang;
  }

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickSoil() async {
    final file = await pickImage(context);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() => _soilBytes = bytes);
  }

  void _clearSoil() {
    setState(() => _soilBytes = null);
    context.read<CropAdvisorCubit>().clearSoil();
  }

  void _identify() {
    final bytes = _soilBytes;
    if (bytes == null) return;
    context.read<CropAdvisorCubit>().classifySoil(bytes, lang: context.isArabic ? 'ar' : 'en');
  }

  /// `handleAutoFill`: last reading of the dashboard's selected device.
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
        String v(String k) {
          final x = s[k];
          if (x == null || x == 0 || x == '') return '0';
          return '$x';
        }

        setState(() {
          _ctl['N']!.text = v('nitrogen');
          _ctl['P']!.text = v('phosphorus');
          _ctl['K']!.text = v('potassium');
          _ctl['temp']!.text = v('temperature');
          _ctl['hum']!.text = v('humidity');
          _ctl['ph']!.text = v('ph');
        });
      } else {
        await showWebAlert(context, ar ? 'لا توجد بيانات قراءة لهذا الجهاز' : 'No live data available for this device');
      }
    } catch (_) {}
  }

  void _recommend() {
    final farm = maybeFarmContext(context);
    final inputs = {for (final e in _ctl.entries) e.key: parseNum(e.value.text) ?? 0};
    _reveal();
    context.read<CropAdvisorCubit>().recommend(
      inputs: inputs,
      context: farm?.state.asRequestContext ?? const {},
      lang: context.isArabic ? 'ar' : 'en',
    );
  }

  /// `revealOnPhone`: bring the result card into view.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _resultKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), alignment: 0.05);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final hasFarm = maybeFarmContext(context) != null;
    return BlocConsumer<CropAdvisorCubit, CropAdvisorState>(
      listenWhen: (a, b) => a.alertSeq != b.alertSeq && b.alert != null,
      listener: (ctx, st) => showWebAlert(ctx, st.alert!),
      builder: (context, st) {
        final cubit = context.read<CropAdvisorCubit>();
        final showResultPlaceholder = !st.isStreaming && !st.isComplete && !st.hasError && !st.loadingCrops;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Row(
              children: [
                Icon(Icons.grass, color: p.leaf, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(wtOr(context, 'crops.title', 'Crop Recommendation'),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              context.l('Discover optimal crop pairings based on soil analytics and environmental factors.',
                  'اكتشف أنسب المحاصيل لأرضك حسب تحليل التربة والظروف البيئية.'),
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            if (hasFarm) ...[const GlobalContextBar(hideCropFields: true), const SizedBox(height: 16)],
            // Step 1: soil image.
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(wtOr(context, 'crops.step1', 'Soil Origin'),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                        if (_soilBytes != null && !st.loadingSoil)
                          TextButton.icon(
                            onPressed: _clearSoil,
                            style: TextButton.styleFrom(foregroundColor: Colors.red),
                            icon: const Icon(Icons.close, size: 14),
                            label: const Text('Clear', style: TextStyle(fontSize: 12)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_soilBytes == null)
                      InkWell(
                        onTap: _pickSoil,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          height: 160,
                          decoration: BoxDecoration(
                            color: p.leaf.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.leaf.withValues(alpha: 0.5), width: 2),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.upload, size: 28, color: p.leaf),
                              const SizedBox(height: 8),
                              Text(wtOr(context, 'crops.uploadLabel', 'Upload Soil Image'),
                                  style: const TextStyle(fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                      )
                    else
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          height: 160,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(_soilBytes!, fit: BoxFit.cover),
                              if (st.loadingSoil)
                                Container(
                                  color: Colors.white.withValues(alpha: 0.4),
                                  alignment: Alignment.center,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1B263B).withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(width: 8, height: 8, decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle)),
                                        const SizedBox(width: 8),
                                        Text(wtOr(context, 'crops.scanning', 'SCANNING'),
                                            style: const TextStyle(color: Colors.white, fontSize: 12, letterSpacing: 2)),
                                      ],
                                    ),
                                  ),
                                )
                              else if (st.soilType.isEmpty)
                                Container(
                                  color: const Color(0xFF1B263B).withValues(alpha: 0.2),
                                  alignment: Alignment.center,
                                  child: FilledButton(
                                    onPressed: _identify,
                                    style: FilledButton.styleFrom(backgroundColor: p.leaf),
                                    child: Text(wtOr(context, 'crops.detectBtn', 'Identify Soil')),
                                  ),
                                ),
                              if (st.soilType.isNotEmpty && !st.loadingSoil && st.soilStream.isEmpty)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    color: const Color(0xFF1B263B).withValues(alpha: 0.9),
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        Text(wtOr(context, 'crops.detected', 'Detected'),
                                            style: TextStyle(color: p.leaf, fontSize: 12, fontWeight: FontWeight.bold)),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            context.wtMap('crops.soil_types')[st.soilType] ?? st.soilType,
                                            textAlign: TextAlign.end,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (st.soilStream.isNotEmpty || st.soilThinking.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      DiagnosticsPanel(
                        isStreaming: st.loadingSoil,
                        streamContent: st.soilStream,
                        thinkingContent: st.soilThinking,
                        isThinking: st.isSoilThinking,
                        isComplete: st.isSoilComplete,
                        onRetry: _identify,
                        onNewAnalysis: cubit.resetSoilStream,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Step 2: environment.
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
                            Icon(Icons.monitor_heart_outlined, size: 18, color: p.accent),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(wtOr(context, 'crops.step2', 'Local Environment'),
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
                          label: Text(wtOr(context, 'crops.autoFill', 'Auto-fill'),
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
                          for (final e in _ctl.entries)
                            SizedBox(
                              width: w,
                              child: ValidatedNumberField(
                                fieldKey: e.key,
                                controller: e.value,
                                label: context.wt('crops.inputs.${_labelKeys[e.key]}'),
                              ),
                            ),
                        ],
                      );
                    }),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: st.loadingCrops ? null : _recommend,
                      style: FilledButton.styleFrom(
                        backgroundColor: p.accent,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: st.loadingCrops
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.grass),
                      label: Text(
                        st.loadingCrops
                            ? wtOr(context, 'crops.processing', 'Processing...')
                            : wtOr(context, 'crops.btn', 'Get Recommendations'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            KeyedSubtree(
              key: _resultKey,
              child: showResultPlaceholder
                  ? Card(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 44,
                              backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                              child: Icon(Icons.grass, size: 44, color: scheme.outline),
                            ),
                            const SizedBox(height: 16),
                            Text(wtOr(context, 'crops.results', 'Submit parameters to generate optimal crop yields.'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500)),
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
                      onRetry: _recommend,
                      onNewAnalysis: cubit.resetAnalysis,
                    ),
            ),
          ],
        );
      },
    );
  }
}
