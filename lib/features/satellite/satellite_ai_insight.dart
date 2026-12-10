import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../core/config/app_config.dart';
import '../../core/config/app_themes.dart';
import '../../core/error/app_exception.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../ai_models/ai_helpers.dart';
import 'data/satellite_models.dart';

/// Web `components/SatelliteAIInsight.js`: the vision model reads the
/// satellite images + indices with the farm context (`/satellite-ai-insight`).
class SatelliteAIInsight extends StatefulWidget {
  const SatelliteAIInsight({super.key, required this.results});
  final SatelliteResult results;

  @override
  State<SatelliteAIInsight> createState() => _SatelliteAIInsightState();
}

class _SatelliteAIInsightState extends State<SatelliteAIInsight> {
  final _run = SseRun();
  String _text = '';
  String _status = 'idle'; // idle | loading | done | error
  String _error = '';
  int? _cost;

  @override
  void initState() {
    super.initState();
    AppConfig.load(context.read<ApiClient>()).then((c) {
      if (mounted) setState(() => _cost = c.satelliteAiCost > 0 ? c.satelliteAiCost : null);
    });
  }

  @override
  void didUpdateWidget(covariant SatelliteAIInsight old) {
    super.didUpdateWidget(old);
    // A new analysis invalidates the previous reading.
    if (!identical(old.results, widget.results)) {
      _run.cancel();
      _text = '';
      _status = 'idle';
      _error = '';
    }
  }

  @override
  void dispose() {
    _run.cancel();
    super.dispose();
  }

  String _l(String en, String ar) => context.l(en, ar);

  Future<void> _start() async {
    final api = context.read<ApiClient>();
    final farm = maybeFarmContext(context);
    final lang = context.isArabic ? 'ar' : 'en';
    final noCredits = _l('Not enough credits. Top up and try again.', 'رصيدك غير كافٍ. اشحن رصيدك ثم حاول مرة أخرى.');
    final failed = _l('The analysis failed, please try again.', 'تعذر التحليل الآن، حاول مرة أخرى.');
    final r = widget.results;
    setState(() {
      _text = '';
      _error = '';
      _status = 'loading';
    });
    var acc = '';
    try {
      final finished = await _run.run(
        api.streamSse('/satellite-ai-insight', body: {
          'lang': lang,
          'farm_id': farm?.state.activeFarmId,
          'meta': r.meta,
          'indices': r.indicesRaw,
          'rgb_url': r.rgbCurrentUrl,
          'ndvi_url': r.indices.where((i) => i.key == 'ndvi').firstOrNull?.currentUrl,
          'context': farm?.state.asRequestContext ?? const {},
        }),
        (ev) {
          if (!mounted) return;
          if (ev.content != null && ev.content!.isNotEmpty) {
            acc += ev.content!;
            setState(() => _text = acc);
          }
          if (ev.error != null) setState(() => _error = ev.error!);
        },
      );
      if (!mounted) return;
      if (!finished) {
        setState(() => _status = acc.trim().isNotEmpty ? 'done' : 'idle');
        return;
      }
      setState(() {
        _status = acc.trim().isNotEmpty ? 'done' : 'error';
        if (acc.trim().isEmpty && _error.isEmpty) _error = failed;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is InsufficientCreditsException
            ? noCredits
            : (e is AppException && e.message.isNotEmpty && !e.message.startsWith('API Error') ? e.message : failed);
        _status = 'error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final busy = _status == 'loading';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [p.accent.withValues(alpha: 0.06), p.leaf.withValues(alpha: 0.06)]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.center_focus_strong, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_l('AI reading of the images', 'قراءة الذكاء الاصطناعي للصور'),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(
                      _l('Reads the satellite image, the NDVI map and the indices together with your farm data, and lists likely problems and what to do.',
                          'يحلل صورة القمر الصناعي وخريطة NDVI والمؤشرات مع بيانات مزرعتك، ويحدد المشاكل المحتملة وإيه المطلوب.'),
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: busy
                ? FilledButton.icon(
                    onPressed: _run.cancel,
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF43F5E)),
                    icon: const Icon(Icons.stop_circle_outlined, size: 16),
                    label: Text(_l('Stop', 'إيقاف')),
                  )
                : FilledButton.icon(
                    onPressed: _start,
                    style: FilledButton.styleFrom(backgroundColor: p.accent),
                    icon: Icon(_status == 'done' ? Icons.replay : Icons.center_focus_strong, size: 16),
                    label: Text([
                      _status == 'done' ? _l('New analysis', 'تحليل جديد') : _l('Analyze with AI', 'حلّل بالذكاء الاصطناعي'),
                      if (_cost != null) '· $_cost ${_l('credits', 'رصيد')}',
                    ].join(' ')),
                  ),
          ),
          if (busy && _text.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
                const SizedBox(width: 8),
                Text(_l('Analyzing...', 'جاري التحليل...'), style: TextStyle(color: scheme.onSurfaceVariant)),
              ]),
            ),
          if (_text.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: MarkdownBody(data: _text, selectable: !busy),
            ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error, style: const TextStyle(fontSize: 13, color: Color(0xFFE11D48))),
            ),
        ],
      ),
    );
  }
}
