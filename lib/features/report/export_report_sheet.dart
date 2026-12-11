import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/config/app_themes.dart';
import '../../core/context/farm_context.dart';
import '../../core/localization/app_lang.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/image_guards.dart';
import '../../core/utils/translate.dart';
import '../auth/bloc/auth_cubit.dart';
import 'export_report_builder.dart';
import 'pdf_saver.dart';

/// Opens the export dialog (port of the web `components/ExportReportModal.js`)
/// as a full-height bottom sheet.
Future<void> showExportReportSheet(BuildContext context) {
  final deps = ExportReportDeps.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => FractionallySizedBox(
      heightFactor: 0.94,
      child: ExportReportPanel(deps: deps, onClose: () => Navigator.of(ctx).maybePop()),
    ),
  );
}

/// What the panel needs from the app, read once from the opener's context
/// (the sheet route may sit above the shell's providers).
class ExportReportDeps {
  const ExportReportDeps({required this.api, this.userId, this.userName = '', this.farms = const []});

  final ApiClient api;
  final int? userId;
  final String userName;
  final List<Map<String, dynamic>> farms;

  static ExportReportDeps of(BuildContext context) {
    final api = context.read<ApiClient>();
    int? uid = api.userId;
    String name = '';
    try {
      final s = context.read<AuthCubit>().state;
      uid = s.userId ?? uid;
      name = s.name ?? '';
    } catch (_) {}
    var farms = const <Map<String, dynamic>>[];
    try {
      farms = context.read<FarmContextCubit>().state.farms;
    } catch (_) {}
    return ExportReportDeps(api: api, userId: uid, userName: name, farms: farms);
  }
}

// Remembered between openings, like the web modal's `prev.*` values.
String _lastFarmName = '';
String _lastReporterName = '';
final Map<String, bool> _lastSections = {for (final id in exportSectionIds) id: true};

class ExportReportPanel extends StatefulWidget {
  const ExportReportPanel({super.key, required this.deps, this.onClose});

  final ExportReportDeps deps;

  /// Called after a successful download/share; null when embedded.
  final VoidCallback? onClose;

  @override
  State<ExportReportPanel> createState() => _ExportReportPanelState();
}

class _ExportReportPanelState extends State<ExportReportPanel> {
  late final TextEditingController _farm;
  late final TextEditingController _reporter;
  late String _lang = AppLang.current == 'en' ? 'en' : 'ar';
  bool _loading = false;
  String _status = '';
  String _notice = '';
  Uint8List? _pdf;
  bool _farmListOpen = false;

  ApiClient get _api => widget.deps.api;

  @override
  void initState() {
    super.initState();
    final farms = widget.deps.farms;
    _reporter = TextEditingController(text: _lastReporterName.isNotEmpty ? _lastReporterName : widget.deps.userName);
    _farm = TextEditingController(
      text: _lastFarmName.isNotEmpty
          ? _lastFarmName
          : (farms.length == 1 ? '${farms.first['farm_name'] ?? farms.first['name'] ?? ''}' : ''),
    );
    _api.reports.addListener(_onReportData);
  }

  @override
  void dispose() {
    _api.reports.removeListener(_onReportData);
    _lastFarmName = _farm.text;
    _lastReporterName = _reporter.text;
    _farm.dispose();
    _reporter.dispose();
    super.dispose();
  }

  void _onReportData() {
    if (mounted) setState(() {});
  }

  void _invalidate() => _pdf = null;

  String _t(String key, String fallback) =>
      WebT.has('exportModal.$key') ? context.wt('exportModal.$key') : fallback;
  String _c(String key, String fallback) => WebT.has('common.$key') ? context.wt('common.$key') : fallback;

  List<String> get _farmNames {
    final names = <String>[];
    for (final f in widget.deps.farms) {
      final n = '${f['farm_name'] ?? f['name'] ?? f['address'] ?? ''}'.trim();
      if (n.isNotEmpty && !names.contains(n)) names.add(n);
    }
    return names;
  }

  // ── PDF generation (web generatePdfBlob) ───────────────────────────────
  Future<Uint8List> _generate() async {
    final data = Map<String, dynamic>.from(_api.reports.data);
    data['module_runs'] = _api.reports.moduleRuns;
    final has = exportHasData(data);
    final sections = Map<String, bool>.from(_lastSections);
    bool on(String id) => (sections[id] ?? true) && (has[id] ?? false);
    final reportLang = _lang;
    final tRep = ReportLabels(reportLang);
    final isReportAr = reportLang == 'ar';
    final uiAr = context.isArabic;
    final s = (
      sat: _t('statusSat', 'Downloading Satellite Images...'),
      images: _t('statusImages', 'Preparing images...'),
      assemble: _t('statusAssemble', 'Translating & Assembling Data...'),
      translate: _t('statusTranslate', 'Translating AI output...'),
      gen: _t('statusGen', 'Generating PDF...'),
      sizeWarning: _t('sizeWarning', 'Some images were omitted to keep the report under the size limit.'),
      defaultFarm: _t('defaultFarmName', isReportAr ? 'مزرعة ذكية' : 'Smart Farm'),
      defaultReporter: _t('defaultReporter', isReportAr ? 'مدير النظام' : 'Admin'),
    );

    setState(() => _notice = '');
    var satFailures = 0;
    var omitted = 0;

    Future<String?> capImage(dynamic dataUrl, {int maxEdge = maxImageEdgePx, int maxBytes = maxImageBytes}) async {
      if (dataUrl is! String || !dataUrl.startsWith('data:')) return null;
      try {
        final out = await capDataUrlAsync(dataUrl, maxEdge: maxEdge, maxBytes: maxBytes);
        if (out == null) omitted++;
        return out;
      } catch (_) {
        omitted++;
        return null;
      }
    }

    // ── Satellite imagery ──
    final satOut = <String, dynamic>{};
    final satData = data['satellite_data'];
    if (on('satellite') && satData is Map) {
      setState(() => _status = s.sat);
      final keys = ['rgb', 'ndvi', 'ndmi', 'ndwi', 'ndre', 'gndvi', 'savi'].where((k) => satData[k] != null).toList();
      final tasks = <(String, String, String?)>[];
      for (final k in keys) {
        final d = satData[k] is Map ? satData[k] as Map : const {};
        tasks.add((k, 'new', d['current_url']?.toString()));
        tasks.add((k, 'old', d['past_url']?.toString()));
      }
      final fetched = await runWithConcurrency(tasks, 3, (task) async {
        final (key, slot, url) = task;
        final r = await _fetchImageDataUrl(url);
        if (r.attempted && r.data == null) satFailures++;
        final capped = r.data != null
            ? await capImage(r.data, maxEdge: maxSatImageEdgePx, maxBytes: maxSatImageBytes)
            : null;
        return (key: key, slot: slot, map: capped, failed: r.attempted && capped == null);
      });
      final byKey = {for (final f in fetched) '${f.slot}_${f.key}': f};
      final insights = tRep.map('satellite');
      for (final k in keys) {
        final d = satData[k] is Map ? satData[k] as Map : const {};
        for (final slot in const ['new', 'old']) {
          final f = byKey['${slot}_$k'];
          final val = slot == 'new' ? d['current_val'] : d['past_val'];
          final insight = slot == 'new' ? d['current_insight'] : d['past_insight'];
          final v = double.tryParse('${val ?? ''}') ?? 0;
          satOut['${slot}_$k'] = {
            'map': f?.map,
            'unavailable': f?.failed ?? false,
            'val': v == 0 ? 0 : double.parse(v.toStringAsFixed(2)),
            'insight': k == 'rgb'
                ? ''
                : (insights['$insight'] ?? ((insight == null || '$insight'.isEmpty) ? 'N/A' : '$insight')),
          };
        }
      }
    }

    // ── Photographic evidence ──
    if (!mounted) throw StateError('closed');
    setState(() => _status = s.images);
    final leaf = data['leaf_diagnosis'] is Map ? data['leaf_diagnosis'] as Map : const {};
    final leafInput = on('leaf') ? await capImage(data['leaf_input_image_base64']) : null;
    final leafMask = on('leaf') ? await capImage(leaf['mask_image_base64']) : null;
    final soilInput = on('soil') ? await capImage(data['soil_input_image_base64']) : null;

    var deviceImagery = <dynamic>[];
    if (on('device_map') && data['device_imagery'] is List) {
      Future<Map<String, dynamic>> capDevice(dynamic dev) async => <String, dynamic>{
            if (dev is Map) ...dev,
            'image_base64': await capImage(dev is Map ? dev['image_base64'] : null,
                maxEdge: maxMapImageEdgePx, maxBytes: maxMapImageBytes),
          };
      deviceImagery = await Future.wait([
        for (final dev in (data['device_imagery'] as List).take(4)) capDevice(dev),
      ]);
    }

    Map<String, dynamic> advancedAi = {};
    if (on('advanced_ai') && data['advanced_ai'] is Map) {
      final src = Map<String, dynamic>.from(data['advanced_ai'] as Map);
      final turns = src['turns'] is List ? src['turns'] as List : const [];
      final atts = src['attachments'] is List ? (src['attachments'] as List).take(2).toList() : const [];
      Future<Map<String, dynamic>> capAtt(dynamic a) async => <String, dynamic>{
            'name': a is Map ? (a['name'] ?? '') : '',
            'mime': a is Map ? (a['mime'] ?? 'image/jpeg') : 'image/jpeg',
            'image_base64': await capImage(a is Map ? a['image_base64'] : null),
          };
      final capped = await Future.wait([for (final a in atts) capAtt(a)]);
      advancedAi = {
        ...src,
        'turns': turns.length > 6 ? turns.sublist(turns.length - 6) : turns,
        'attachments': capped.where((a) => a['image_base64'] != null).toList(),
      };
    }

    // ── Label localisation ──
    if (!mounted) throw StateError('closed');
    setState(() => _status = s.assemble);
    final loc = localiseReportLabels(data, tRep);

    var aiText = '${data['ai_consultant_text'] ?? ''}';
    final currentLang = uiAr ? 'ar' : 'en';
    if (reportLang != currentLang && aiText.isNotEmpty) {
      setState(() => _status = s.translate);
      aiText = await TextTranslator.translate(aiText, reportLang);
    }

    // ── Payload ──
    final cleanIot = sanitizeIotData(data['iot_data']);
    final declared = data['iot_sensors_available'] is List
        ? (data['iot_sensors_available'] as List).where((k) => cleanIot.containsKey(k)).toList()
        : const [];
    final soilCls = data['soil_classification'] is Map ? data['soil_classification'] as Map : const {};
    final leavesDetected = leaf['leaves_detected'];
    Map<String, dynamic> payload = {
      'options': {
        for (final id in exportSectionIds) exportOptionKeys[id]!: on(id),
        'language': reportLang,
      },
      'farm_name': _farm.text.isNotEmpty ? _farm.text : s.defaultFarm,
      'farmer_name': _reporter.text.isNotEmpty ? _reporter.text : s.defaultReporter,
      'logo_url': null,
      'user_id': widget.deps.userId,
      'schema_version': 2,
      'iot_data': cleanIot,
      'iot_sensors_available': declared.isNotEmpty ? declared : cleanIot.keys.toList(),
      'iot_device': data['iot_device'] ?? {},
      'iot_ai_status': loc['iot_ai_status'],
      'iot_ai_confidence': double.tryParse('${data['iot_ai_confidence'] ?? ''}') ?? 0,
      'iot_rag_text': data['iot_rag_text'] ?? '',
      'weather_data': data['weather_data'] ?? {},
      'iot_history': data['iot_history'] ?? {},
      'device_imagery': deviceImagery,
      'leaf_diagnosis': {
        'diagnosis': loc['leaf_diagnosis'],
        'confidence': leaf['confidence'] ?? 0,
        'leaves_detected': leavesDetected is num ? leavesDetected : null,
        'mask_image_base64': leafMask,
      },
      'leaf_input_image_base64': leafInput,
      'soil_classification': {'soil_type': loc['soil_type'], 'confidence': soilCls['confidence'] ?? 0},
      'soil_input_image_base64': soilInput,
      'soil_ai_text': data['soil_ai_text'] ?? '',
      'crop_inputs': loc['crop_inputs'],
      'crop_recommendations': loc['crop_recommendations'],
      'crop_ai_text': data['crop_ai_text'] ?? '',
      'yield_inputs': loc['yield_inputs'],
      'yield_prediction': data['yield_prediction'] ?? {},
      'yield_ai_text': data['yield_ai_text'] ?? '',
      'advanced_ai': advancedAi,
      'satellite_data': satOut,
      'sat_date_current': data['sat_date_current'] ?? 'N/A',
      'sat_date_past': data['sat_date_past'] ?? 'N/A',
      'satellite_area': double.tryParse('${data['satellite_area'] ?? ''}') ?? 0,
      'accounting_summary': data['accounting_summary'] ?? {},
      'accounting_revenue_breakdown': data['accounting_revenue_breakdown'] is List ? data['accounting_revenue_breakdown'] : [],
      'accounting_expense_breakdown': data['accounting_expense_breakdown'] is List ? data['accounting_expense_breakdown'] : [],
      'accounting_ai_text': data['accounting_ai_text'] ?? '',
      'control_automation': data['control_automation'] ?? {},
      'control_ai_text': data['control_ai_text'] ?? '',
      'ai_consultant_text': aiText,
      'module_runs': data['module_runs'] ?? {},
    };

    var dropped = const <String>[];
    try {
      final guarded = enforceImageBudget(payload);
      payload = guarded.payload;
      dropped = guarded.dropped;
    } catch (_) {}

    final notes = <String>[
      if (satFailures > 0)
        uiAr ? 'تعذر تحميل $satFailures من صور الأقمار الصناعية.' : '$satFailures satellite image(s) could not be downloaded.',
      if (omitted > 0)
        uiAr ? 'تم استبعاد $omitted صورة لتعذر ضغطها.' : '$omitted image(s) were omitted because they could not be compressed.',
      if (dropped.isNotEmpty) s.sizeWarning,
    ];
    if (!mounted) throw StateError('closed');
    setState(() {
      _notice = notes.join(' ');
      _status = s.gen;
    });
    return _api.postPdf('/generate-report', body: payload);
  }

  /// 15 s per attempt, two attempts; relative URLs go through the API base.
  Future<({String? data, bool attempted})> _fetchImageDataUrl(String? url) async {
    if (url == null || url.isEmpty) return (data: null, attempted: false);
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        List<int>? bytes;
        if (url.startsWith('http')) {
          final res = await Dio().get<List<int>>(
            url,
            options: Options(responseType: ResponseType.bytes, receiveTimeout: const Duration(seconds: 15), sendTimeout: const Duration(seconds: 15)),
          ).timeout(const Duration(seconds: 15));
          bytes = res.data;
        } else {
          final res = await _api.getBytes(url).timeout(const Duration(seconds: 15));
          bytes = res.data;
        }
        if (bytes == null || bytes.isEmpty) continue;
        final b = Uint8List.fromList(bytes);
        return (data: toDataUrl(b, mime: sniffImageMime(b, fallback: 'image/png')), attempted: true);
      } catch (_) {}
    }
    return (data: null, attempted: true);
  }

  Future<Uint8List?> _ensurePdf() async {
    if (_pdf != null) return _pdf;
    final bytes = await _generate();
    if (mounted) setState(() => _pdf = bytes);
    return bytes;
  }

  String get _fileName {
    final d = DateTime.now().toUtc().toIso8601String().split('T').first;
    return 'SmartFarm_Report_$d.pdf';
  }

  Future<void> _run(Future<bool> Function(Uint8List bytes) action) async {
    setState(() => _loading = true);
    try {
      final bytes = await _ensurePdf();
      if (bytes == null || !mounted) return;
      final done = await action(bytes);
      if (done && mounted) widget.onClose?.call();
    } catch (e) {
      if (!mounted || (e is StateError)) return;
      final title = _t('exportFailed', context.isArabic ? 'فشل التصدير' : 'Export Failed');
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text('$title:\n\n$e'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _status = '';
        });
      }
    }
  }

  Future<void> _download() => _run((bytes) async {
        final path = await savePdf(bytes, _fileName, title: _t('downloadBtn', 'Download PDF'));
        return path != null;
      });

  Future<void> _share() => _run((bytes) async {
        await sharePdf(bytes, _fileName);
        return true;
      });

  // ── UI ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final data = Map<String, dynamic>.from(_api.reports.data)..['module_runs'] = _api.reports.moduleRuns;
    final has = exportHasData(data);
    final labels = {
      'iot': _t('iot', 'IoT Sensor Readings'),
      'weather': _t('weather', 'Live Weather'),
      'history': _t('history', 'Historical Readings'),
      'device_map': _t('deviceMap', 'Device Satellite Map'),
      'leaf': _t('leaf', 'Leaf Disease Detection'),
      'soil': _t('soil', 'Soil Type Detection'),
      'crop': _t('crop', 'Crop Recommendation'),
      'yield': _t('yield', 'Yield Estimator'),
      'advanced_ai': _t('advancedAi', 'Advanced AI Consultant'),
      'satellite': _t('satellite', 'Satellite Imagery'),
      'accounting': _t('accounting', 'Farm Accounting'),
      'control': _t('control', 'Control & Automation'),
      'consultant': _t('consultant', 'AI Consultant'),
    };
    InputDecoration deco({String? hint, Widget? suffix}) => InputDecoration(
          hintText: hint,
          suffixIcon: suffix,
          filled: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        );
    Widget label(String text) => Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 4),
          child: Text(text.toUpperCase(),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1, color: scheme.onSurfaceVariant)),
        );

    final names = _farmNames;
    final q = _farm.text.trim().toLowerCase();
    final shown = (q.isNotEmpty && !names.any((n) => n.toLowerCase() == q))
        ? names.where((n) => n.toLowerCase().contains(q)).toList()
        : names;

    return Material(
      color: scheme.surface,
      child: Column(children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.description_outlined, color: p.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(_c('export', 'Export Complete Report'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            ),
            if (widget.onClose != null)
              IconButton(
                tooltip: context.l('Close', 'إغلاق'),
                onPressed: _loading ? null : widget.onClose,
                icon: const Icon(Icons.close),
              ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              label(_c('farmName', 'Farm Name')),
              TapRegion(
                onTapOutside: (_) {
                  if (_farmListOpen) setState(() => _farmListOpen = false);
                },
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    controller: _farm,
                    enabled: !_loading,
                    onTap: () {
                      if (names.isNotEmpty) setState(() => _farmListOpen = true);
                    },
                    onChanged: (_) => setState(() {
                      _invalidate();
                      _farmListOpen = true;
                    }),
                    decoration: deco(
                      hint: names.isNotEmpty ? context.l('Pick one of your farms or type a name', 'اختر من مزارعك أو اكتب اسماً') : null,
                      suffix: names.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.l('My farms', 'مزارعي'),
                              icon: AnimatedRotation(
                                turns: _farmListOpen ? 0.5 : 0,
                                duration: const Duration(milliseconds: 150),
                                child: const Icon(Icons.expand_more),
                              ),
                              onPressed: () => setState(() => _farmListOpen = !_farmListOpen),
                            ),
                    ),
                  ),
                  if (_farmListOpen && shown.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      constraints: const BoxConstraints(maxHeight: 224),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: scheme.outlineVariant),
                        boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black26)],
                      ),
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        children: [
                          for (final n in shown)
                            ListTile(
                              dense: true,
                              leading: Icon(Icons.place_outlined, size: 16, color: p.leaf),
                              title: Text(n,
                                  style: TextStyle(
                                    fontWeight: n == _farm.text ? FontWeight.bold : FontWeight.normal,
                                    color: n == _farm.text ? p.accent : null,
                                  )),
                              onTap: () => setState(() {
                                _farm.text = n;
                                _invalidate();
                                _farmListOpen = false;
                              }),
                            ),
                        ],
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 16),
              label(_c('reporterName', 'Reporter Name')),
              TextField(
                controller: _reporter,
                enabled: !_loading,
                onChanged: (_) => setState(_invalidate),
                decoration: deco(),
              ),
              const SizedBox(height: 16),
              label(_t('reportLang', 'Report Language')),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _lang,
                decoration: deco(),
                items: const [
                  DropdownMenuItem(value: 'en', child: Text('English (Professional)')),
                  DropdownMenuItem(value: 'ar', child: Text('العربية (رسمي)')),
                ],
                onChanged: _loading
                    ? null
                    : (v) => setState(() {
                          _lang = v ?? _lang;
                          _invalidate();
                        }),
              ),
              const SizedBox(height: 24),
              Text(
                _t('includedSections', 'Included Data Modules').toUpperCase(),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.5, color: p.accent),
              ),
              const SizedBox(height: 12),
              for (final id in exportSectionIds)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Tooltip(
                    message: has[id]! ? '' : _t('noDataYet', 'No data generated yet'),
                    child: Opacity(
                      opacity: has[id]! ? 1 : 0.5,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: has[id]! ? scheme.outlineVariant : Colors.transparent),
                          color: has[id]! ? scheme.surface : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                        ),
                        child: CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: p.leaf,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          value: (_lastSections[id] ?? true) && has[id]!,
                          onChanged: (!has[id]! || _loading)
                              ? null
                              : (v) => setState(() {
                                    _lastSections[id] = v ?? false;
                                    _invalidate();
                                  }),
                          title: Text(labels[id]!, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                          subtitle: has[id]! ? null : Text(_t('noDataYet', 'No data generated yet'), style: const TextStyle(fontSize: 11)),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_notice.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.accent.withValues(alpha: 0.2)),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.warning_amber_rounded, size: 14, color: p.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_notice, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.accent)),
                    ),
                  ]),
                ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _loading ? null : _download,
                icon: _loading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.download),
                label: Text(
                  _loading && _status.isNotEmpty ? _status : _t('downloadBtn', 'Download PDF'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _loading ? null : _share,
                icon: const Icon(Icons.share_outlined),
                label: Text(context.l('Share', 'مشاركة'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
