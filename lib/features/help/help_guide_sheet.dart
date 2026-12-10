import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_themes.dart';
import '../../core/config/env.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../support/support_chat.dart';

/// The "!" help for a screen (port of the web `components/HelpGuideModal.js`):
/// the admin-managed tutorials from `GET /tutorials/screen/{tab}` with the
/// built-in guide as a fallback. "Ask the assistant" closes the sheet and
/// opens the smart help bot ([openSupportChat] with mode `bot`).
Future<void> showHelpGuide(BuildContext context, String tabId) async {
  final api = context.read<ApiClient>();
  final ask = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.92,
      child: HelpGuidePanel(api: api, tabId: tabId),
    ),
  );
  if (ask == true && context.mounted) {
    await openSupportChat(context, mode: 'bot', screen: tabId);
  }
}

class _Guide {
  const _Guide(this.title, this.steps, this.tip);
  final String title;
  final List<String> steps;
  final String tip;
}

const _guideIcons = <String, IconData>{
  'dashboard': Icons.monitor_outlined,
  'control': Icons.bolt,
  'crops': Icons.spa_outlined,
  'yield': Icons.trending_up,
  'satellite': Icons.public,
  'advanced_ai': Icons.chat_bubble_outline,
  'billing': Icons.credit_card,
  'accounting': Icons.calculate_outlined,
};

/// Web `GUIDE_CONTENT`, verbatim.
const _guideContent = <String, Map<String, _Guide>>{
  'dashboard': {
    'en': _Guide('IoT Dashboard', [
      'Select a device from the sidebar to view real-time sensor data',
      'View historical charts by adjusting the time interval (1H, 6H, 24H, 7D)',
      "Use 'Manual Lab' to input values manually when sensors are offline",
      "Click 'Deep AI Analysis' for a comprehensive RAG-based diagnosis",
      "Weather data is automatically fetched for your device's location",
    ], 'Tip: The AI uses both sensor data and global context to provide the most accurate diagnosis.'),
    'ar': _Guide('لوحة تحكم إنترنت الأشياء', [
      'اختر جهاز من الشريط الجانبي لعرض بيانات الحساسات في الوقت الفعلي',
      'عرض الرسوم البيانية التاريخية عبر ضبط الفترة الزمنية (1س، 6س، 24س، 7ي)',
      "استخدم 'المختبر اليدوي' لإدخال القيم يدوياً عندما تكون الحساسات غير متصلة",
      "انقر 'التحليل العميق بالذكاء الاصطناعي' لتشخيص شامل قائم على RAG",
      'يتم جلب بيانات الطقس تلقائياً بناءً على موقع جهازك',
    ], 'نصيحة: يستخدم الذكاء الاصطناعي بيانات الحساسات والسياق العام لتقديم أدق تشخيص.'),
  },
  'control': {
    'en': _Guide('Farm Control & Automation', [
      'Toggle actuators (pumps, LEDs, valves) on/off with a single tap',
      'Create Cron schedules for time-based automation',
      'Set Threshold triggers to activate devices based on sensor readings',
      "Use 'AI Suggest' to generate optimal schedules automatically",
      'Edit or delete schedules from the schedule list',
    ], 'Tip: AI-suggested schedules analyze your IoT data and weather to recommend the best automation plan.'),
    'ar': _Guide('التحكم والأتمتة', [
      'تشغيل/إيقاف المشغلات (مضخات، إضاءة، صمامات) بنقرة واحدة',
      'إنشاء جداول Cron للأتمتة الزمنية',
      'ضبط مشغلات العتبة لتنشيط الأجهزة بناءً على قراءات الحساسات',
      "استخدم 'اقتراح الذكاء الاصطناعي' لإنشاء جداول مثالية تلقائياً",
      'تعديل أو حذف الجداول من قائمة الجداول',
    ], 'نصيحة: الجداول المقترحة بالذكاء الاصطناعي تحلل بيانات IoT والطقس لتوصية بأفضل خطة أتمتة.'),
  },
  'crops': {
    'en': _Guide('Crop Recommendation', [
      'Upload a soil image to identify soil type (optional)',
      'Set the Global Context bar with your crop type, season, and irrigation',
      'Enter N, P, K, temperature, humidity, and pH values',
      "Click 'Auto-Fill Sensors' to populate data from your IoT device",
      "Click 'Get Recommendations' to receive AI-powered crop suggestions",
    ], 'Tip: Soil image upload is optional — the AI can use your Global Context settings as a fallback.'),
    'ar': _Guide('توصية المحاصيل', [
      'ارفع صورة تربة لتحديد نوع التربة (اختياري)',
      'اضبط شريط السياق العام بنوع المحصول والموسم ونوع الري',
      'أدخل قيم N، P، K، الحرارة، الرطوبة، والأس الهيدروجيني',
      "انقر 'تعبئة تلقائية' لملء البيانات من جهاز IoT الخاص بك",
      "انقر 'احصل على التوصيات' للحصول على اقتراحات محاصيل بالذكاء الاصطناعي",
    ], 'نصيحة: رفع صورة التربة اختياري — يمكن للذكاء الاصطناعي استخدام إعدادات السياق العام كبديل.'),
  },
  'yield': {
    'en': _Guide('Yield Prediction', [
      'Select the crop type from the dropdown menu',
      'Enter water availability (rainfall) and soil nutrient values',
      "Use 'Auto-Fill Sensors' to pull data from your IoT device",
      "Click 'Calculate Expected Yield' to run the ML prediction model",
      'View the predicted yield in kg/acre with AI analysis',
    ], 'Tip: The model considers both environmental factors and historical agricultural data for accurate predictions.'),
    'ar': _Guide('توقع الحصاد', [
      'اختر نوع المحصول من القائمة المنسدلة',
      'أدخل توافر المياه (الأمطار) وقيم العناصر الغذائية في التربة',
      "استخدم 'التعبئة التلقائية' لسحب البيانات من جهاز IoT",
      "انقر 'حساب التوقع' لتشغيل نموذج التعلم الآلي",
      'عرض الإنتاج المتوقع بالكيلوجرام/فدان مع تحليل الذكاء الاصطناعي',
    ], 'نصيحة: يراعي النموذج العوامل البيئية والبيانات الزراعية التاريخية للتنبؤات الدقيقة.'),
  },
  'satellite': {
    'en': _Guide('Satellite Intelligence', [
      "Click on the map or use 'My Location' to select a target area",
      'Draw a polygon for precise farm boundary analysis',
      'Set date range and cloud cover parameters',
      "Click 'Run Analysis' to fetch Sentinel-2 satellite data",
      'View NDVI, NDMI, NDWI, and other vegetation indices side by side',
    ], 'Tip: Use the comparison period to track changes in crop health over time.'),
    'ar': _Guide('الاستخبارات الفضائية', [
      "انقر على الخريطة أو استخدم 'موقعي' لتحديد المنطقة المستهدفة",
      'ارسم مضلعاً لتحليل دقيق لحدود المزرعة',
      'حدد نطاق التاريخ ومعايير الغطاء السحابي',
      "انقر 'تشغيل التحليل' لجلب بيانات قمر Sentinel-2",
      'عرض مؤشرات NDVI وNDMI وNDWI ومؤشرات النبات الأخرى جنباً إلى جنب',
    ], 'نصيحة: استخدم فترة المقارنة لتتبع التغيرات في صحة المحصول بمرور الوقت.'),
  },
  'advanced_ai': {
    'en': _Guide('AI Consultant', [
      'Type your agricultural question in the chat input',
      'Attach images (leaf, soil, crop) for visual analysis',
      'The AI streams responses in real-time with reasoning steps',
      'View chat history and resume previous conversations',
      'Responses include emoji-rich formatting with tables and actionable steps',
    ], 'Tip: You can ask complex multi-part questions — the AI retains conversation context.'),
    'ar': _Guide('المستشار الذكي', [
      'اكتب سؤالك الزراعي في حقل الدردشة',
      'أرفق صوراً (أوراق، تربة، محاصيل) للتحليل البصري',
      'يبث الذكاء الاصطناعي الردود في الوقت الفعلي مع خطوات التفكير',
      'عرض سجل الدردشة واستئناف المحادثات السابقة',
      'تتضمن الردود تنسيقاً غنياً بالرموز التعبيرية مع جداول وخطوات عملية',
    ], 'نصيحة: يمكنك طرح أسئلة معقدة متعددة الأجزاء — يحتفظ الذكاء الاصطناعي بسياق المحادثة.'),
  },
  'billing': {
    'en': _Guide('Billing & Credits', [
      'Choose payment method: Vodafone Cash/InstaPay or Bank Transfer',
      'Transfer the subscription amount to the provided account',
      'Take a screenshot of the completed transaction',
      "Upload the receipt in the 'Verify Transaction' section",
      'Credits are added after admin approval (usually within 24 hours)',
    ], 'Tip: Include your registered email in the bank transfer reference for faster verification.'),
    'ar': _Guide('الفوترة والرصيد', [
      'اختر طريقة الدفع: فودافون كاش/إنستاباي أو تحويل بنكي',
      'حوّل مبلغ الاشتراك إلى الحساب المقدم',
      'التقط لقطة شاشة للمعاملة المكتملة',
      "ارفع إيصال الدفع في قسم 'التحقق من المعاملة'",
      'يُضاف الرصيد بعد موافقة الإدارة (عادةً خلال 24 ساعة)',
    ], 'نصيحة: أدرج بريدك الإلكتروني المسجل في مرجع التحويل البنكي لتسريع التحقق.'),
  },
  'accounting': {
    'en': _Guide('Farm Accounting', [
      'Select a fiscal year and farm to manage',
      'Add revenue and expense nodes using the tree structure',
      'Enter amounts, quantities, and frequencies for each item',
      'View auto-calculated totals and net profit',
      'Generate an AI financial analysis report',
    ], 'Tip: Use categories to organize expenses by type (labor, fertilizer, equipment, etc.).'),
    'ar': _Guide('المحاسبة الزراعية', [
      'اختر السنة المالية والمزرعة للإدارة',
      'أضف عقد الإيرادات والمصروفات باستخدام هيكل الشجرة',
      'أدخل المبالغ والكميات والتكرارات لكل بند',
      'عرض الإجماليات المحسوبة تلقائياً وصافي الربح',
      'إنشاء تقرير تحليل مالي بالذكاء الاصطناعي',
    ], 'نصيحة: استخدم الفئات لتنظيم المصروفات حسب النوع (عمالة، أسمدة، معدات، إلخ).'),
  },
};

/// Web `embedUrl`: the canonical player URL for a YouTube / Vimeo link.
String? tutorialEmbedUrl(String url) {
  final u = Uri.tryParse(url);
  if (u == null || !u.hasScheme) return null;
  final host = u.host.replaceFirst(RegExp(r'^www\.'), '');
  if (host == 'youtube.com' || host == 'm.youtube.com') {
    final id = u.queryParameters['v'] ??
        (u.path.startsWith('/embed/') && u.pathSegments.length > 1 ? u.pathSegments[1] : '');
    return id.isNotEmpty ? 'https://www.youtube-nocookie.com/embed/$id' : null;
  }
  if (host == 'youtu.be') return 'https://www.youtube-nocookie.com/embed/${u.path.substring(1)}';
  if (host == 'vimeo.com') {
    final segs = u.pathSegments.where((s) => s.isNotEmpty).toList();
    return segs.isEmpty ? null : 'https://player.vimeo.com/video/${segs.first}';
  }
  return null;
}

class HelpGuidePanel extends StatefulWidget {
  const HelpGuidePanel({super.key, required this.api, required this.tabId});

  final ApiClient api;
  final String tabId;

  @override
  State<HelpGuidePanel> createState() => _HelpGuidePanelState();
}

class _HelpGuidePanelState extends State<HelpGuidePanel> {
  List<Map<String, dynamic>> _tutorials = const [];
  int _current = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.api.get('/tutorials/screen/${Uri.encodeComponent(widget.tabId)}');
      if (!mounted) return;
      setState(() => _tutorials = rows is List ? rows.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const []);
    } catch (_) {
      if (mounted) setState(() => _tutorials = const []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openVideo(String url) async {
    final embed = url.toLowerCase().startsWith('https://') ? tutorialEmbedUrl(url) : null;
    // Open the original page for YouTube/Vimeo (better app hand-off than the embed URL).
    final target = embed != null ? url : (url.startsWith('/static/') ? Env.resolveMedia(url) : url);
    final uri = Uri.tryParse(target);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final ar = context.isArabic;
    final local = _guideContent[widget.tabId]?[ar ? 'ar' : 'en'] ?? _guideContent[widget.tabId]?['en'];
    final tut = _tutorials.length > _current ? _tutorials[_current] : null;
    final title = tut != null
        ? '${(ar ? tut['title_ar'] : tut['title_en']) ?? ''}'
        : (local?.title ?? widget.tabId.replaceFirst('-', ' '));
    final summary = tut != null ? '${(ar ? tut['summary_ar'] : tut['summary_en']) ?? ''}' : '';
    final rawSteps = tut != null ? (ar ? tut['steps_ar'] : tut['steps_en']) : null;
    final steps = tut != null
        ? (rawSteps is List ? rawSteps.map((e) => '$e').toList() : const <String>[])
        : (local?.steps ?? const <String>[]);
    final tip = tut == null ? local?.tip : null;
    final icon = _guideIcons[widget.tabId] ?? Icons.help_outline;
    final muted = scheme.onSurface.withValues(alpha: 0.6);
    final video = tut == null ? '' : '${tut['video_url'] ?? ''}';

    return Material(
      color: scheme.surface,
      child: Column(children: [
        // Header
        Container(
          color: p.sand.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.05 : 0.4),
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
          child: Row(children: [
            Icon(icon, color: p.leaf, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            IconButton(
              tooltip: ar ? 'إغلاق' : 'Close',
              onPressed: () => Navigator.of(context).pop(false),
              icon: const Icon(Icons.close),
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(color: p.leaf),
                    const SizedBox(height: 12),
                    Text(ar ? 'جاري تحميل الشرح...' : 'Loading the guide...', style: TextStyle(color: muted)),
                  ]),
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (_tutorials.length > 1) ...[
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final (i, tt) in _tutorials.indexed)
                          ChoiceChip(
                            label: Text('${(ar ? tt['title_ar'] : tt['title_en']) ?? ''}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            selected: i == _current,
                            selectedColor: p.accent,
                            labelStyle: TextStyle(color: i == _current ? Colors.white : null),
                            showCheckmark: false,
                            onSelected: (_) => setState(() => _current = i),
                          ),
                      ]),
                      const SizedBox(height: 20),
                    ],
                    if (tut != null && video.isNotEmpty) ...[
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Material(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(12),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _openVideo(video),
                            child: const Center(child: Icon(Icons.play_circle_fill, size: 64, color: Colors.white)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ] else if (tut != null) ...[
                      Row(children: [
                        Icon(Icons.play_circle_outline, size: 16, color: muted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ar ? 'فيديو الشرح هيكون متاح قريباً.' : 'The video for this screen is coming soon.',
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 20),
                    ],
                    if (summary.isNotEmpty) ...[
                      Text(summary, style: TextStyle(fontSize: 14, height: 1.6, color: scheme.onSurface.withValues(alpha: 0.8))),
                      const SizedBox(height: 20),
                    ],
                    if (steps.isNotEmpty) ...[
                      Row(children: [
                        Icon(Icons.menu_book_outlined, size: 16, color: p.accent),
                        const SizedBox(width: 8),
                        Text(ar ? 'خطوات الاستخدام' : 'How to use',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: p.accent)),
                      ]),
                      const SizedBox(height: 10),
                      for (final (i, step) in steps.indexed)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: scheme.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: p.leaf.withValues(alpha: 0.15), shape: BoxShape.circle),
                              child: Text('${i + 1}',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: p.leafStrong)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: Text(step, style: const TextStyle(fontSize: 14, height: 1.5))),
                          ]),
                        ),
                    ] else if (tut == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Column(children: [
                          Icon(Icons.help_outline, size: 52, color: muted.withValues(alpha: 0.3)),
                          const SizedBox(height: 12),
                          Text(ar ? 'لا يوجد شرح لهذه الصفحة بعد' : 'No guide for this screen yet',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    if (tip != null)
                      Container(
                        margin: const EdgeInsets.only(top: 10),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: p.accent.withValues(alpha: 0.2)),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(Icons.lightbulb_outline, size: 18, color: p.accent),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(tip, style: TextStyle(fontSize: 14, height: 1.5, color: p.accentStrong)),
                          ),
                        ]),
                      ),
                  ],
                ),
        ),
        const Divider(height: 1),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(children: [
              Expanded(
                child: Text(ar ? 'لسه عندك سؤال؟' : 'Still have a question?', style: TextStyle(fontSize: 12, color: muted)),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.of(context).pop(true),
                icon: const Icon(Icons.smart_toy_outlined, size: 16),
                label: Text(ar ? 'اسأل المساعد الذكي' : 'Ask the assistant', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
