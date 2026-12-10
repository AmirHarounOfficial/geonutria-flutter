import 'package:dio/dio.dart' show MultipartFile;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/config/env.dart';
import '../../../core/localization/web_t.dart';
import '../data/admin_repository.dart';
import 'admin_common.dart';

/// Port of `components/admin/AdminContentManagers.js`:
/// TutorialsManager, SponsoredManager and AISettingsPanel.

/// A picked file as a multipart part (bytes on web, a path elsewhere so an
/// 80 MB video is not held in memory).
Future<MultipartFile?> _pickMultipart(List<String> extensions) async {
  final res = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: extensions,
    withData: kIsWeb,
  );
  final f = (res == null || res.files.isEmpty) ? null : res.files.single;
  if (f == null) return null;
  if (f.bytes != null) return MultipartFile.fromBytes(f.bytes!, filename: f.name);
  if (!kIsWeb && f.path != null) return MultipartFile.fromFile(f.path!, filename: f.name);
  return null;
}

/// Brings the editor into view when an item opens (web `useRevealOnOpen`).
void _reveal(GlobalKey key) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
    }
  });
}

ButtonStyle _primary(BuildContext context) => FilledButton.styleFrom(
      backgroundColor: context.palette.accent,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 44),
    );

Widget _spinnerOr(bool busy, IconData icon) => busy
    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
    : Icon(icon, size: 16);

class _ListRow extends StatelessWidget {
  const _ListRow({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onEdit,
    required this.onDelete,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: selected ? p.accent.withValues(alpha: 0.05) : null,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: selected ? p.accent : cs.outlineVariant),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                Text(subtitle, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          IconButton(
            tooltip: context.l('Edit', 'تعديل'),
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            tooltip: context.l('Delete', 'حذف'),
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
          ),
        ],
      ),
    );
  }
}

Widget _check(BuildContext context, bool value, String label, ValueChanged<bool> onChanged) =>
    InkWell(
      onTap: () => onChanged(!value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(value: value, onChanged: (v) => onChanged(v == true)),
          Flexible(child: Text(label, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );

// ───────────────────────────── Tutorials ─────────────────────────────

const _screenKeys = [
  'dashboard', 'control', 'irrigation', 'crops', 'yield', 'satellite', 'pesticide', 'advanced_ai',
  'billing', 'accounting', 'profile', 'vermicompost', 'export', 'admin',
];

class TutorialsManager extends StatefulWidget {
  const TutorialsManager({super.key});

  @override
  State<TutorialsManager> createState() => _TutorialsManagerState();
}

class _TutorialsManagerState extends State<TutorialsManager> {
  List<Json> _rows = const [];
  bool _loading = true;
  bool _editing = false;
  int? _id;
  String _screen = 'dashboard';
  bool _active = true;
  final _order = TextEditingController();
  final _titleAr = TextEditingController();
  final _titleEn = TextEditingController();
  final _sumAr = TextEditingController();
  final _sumEn = TextEditingController();
  final _stepsAr = TextEditingController();
  final _stepsEn = TextEditingController();
  final _video = TextEditingController();
  bool _busy = false;
  AdminNotice? _msg;
  final _editorKey = GlobalKey();

  AdminRepository get _repo => context.read<AdminRepository>();

  @override
  void initState() {
    super.initState();
    for (final c in [_titleAr, _titleEn, _video]) {
      c.addListener(_rebuild);
    }
    _load();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_order, _titleAr, _titleEn, _sumAr, _sumEn, _stepsAr, _stepsEn, _video]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await _repo.tutorials();
      if (mounted) setState(() => _rows = d);
    } catch (_) {
      if (mounted) setState(() => _rows = const []);
    }
    if (mounted) setState(() => _loading = false);
  }

  String _joinSteps(Object? v) => v is List ? v.join('\n') : '${v ?? ''}';

  void _open(Json? r) {
    setState(() {
      _msg = null;
      _editing = true;
      _id = (r?['id'] as num?)?.toInt();
      _screen = '${r?['screen_key'] ?? 'dashboard'}';
      _active = r == null ? true : r['is_active'] == true || r['is_active'] == 1;
      _order.text = '${r?['sort_order'] ?? 0}';
      _titleAr.text = '${r?['title_ar'] ?? ''}';
      _titleEn.text = '${r?['title_en'] ?? ''}';
      _sumAr.text = '${r?['summary_ar'] ?? ''}';
      _sumEn.text = '${r?['summary_en'] ?? ''}';
      _stepsAr.text = r == null ? '' : _joinSteps(r['steps_ar']);
      _stepsEn.text = r == null ? '' : _joinSteps(r['steps_en']);
      _video.text = '${r?['video_url'] ?? ''}';
    });
    _reveal(_editorKey);
  }

  Future<void> _save() async {
    final ar = context.isArabic;
    setState(() {
      _busy = true;
      _msg = null;
    });
    final body = <String, dynamic>{
      'screen_key': _screen,
      'title_ar': _titleAr.text,
      'title_en': _titleEn.text,
      'summary_ar': _sumAr.text,
      'summary_en': _sumEn.text,
      'steps_ar': _stepsAr.text,
      'steps_en': _stepsEn.text,
      'video_url': _video.text.isNotEmpty ? _video.text.trim() : null,
      'is_active': _active,
      'sort_order': jsNumber(_order.text),
    };
    try {
      if (_id != null) {
        await _repo.updateTutorial(_id!, body);
      } else {
        final res = await _repo.createTutorial(body);
        final newId = (res['id'] as num?)?.toInt();
        if (newId != null && mounted) setState(() => _id = newId);
      }
      if (mounted) setState(() => _msg = AdminNotice.ok(ar ? 'تم الحفظ.' : 'Saved.'));
      _load();
    } catch (e) {
      if (mounted) setState(() => _msg = AdminNotice.error(adminErrText(context, e)));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _uploadVideo() async {
    final ar = context.isArabic;
    final id = _id;
    if (id == null) return;
    final file = await _pickMultipart(const ['mp4', 'webm']);
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _msg = AdminNotice.ok(ar ? 'جاري رفع الفيديو...' : 'Uploading video...');
    });
    try {
      final res = await _repo.uploadTutorialVideo(id, file);
      if (!mounted) return;
      final url = '${res['video_url'] ?? ''}';
      setState(() {
        if (url.isNotEmpty) _video.text = url;
        _msg = AdminNotice.ok(ar ? 'تم رفع الفيديو.' : 'Video uploaded.');
      });
      _load();
    } catch (e) {
      if (mounted) setState(() => _msg = AdminNotice.error(adminErrText(context, e)));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove(Json r) async {
    final ar = context.isArabic;
    if (!await adminConfirm(
      context,
      ar ? 'حذف شرح «${r['title_ar']}»؟' : 'Delete "${r['title_en']}"?',
    )) {
      return;
    }
    try {
      final id = (r['id'] as num).toInt();
      await _repo.deleteTutorial(id);
      if (mounted && _editing && _id == id) setState(() => _editing = false);
      _load();
    } catch (e) {
      if (mounted) setState(() => _msg = AdminNotice.error(adminErrText(context, e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: AdminHeading(ar ? 'شروحات الشاشات' : 'Screen tutorials', size: 16)),
                  OutlinedButton.icon(
                    onPressed: () => _open(null),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(ar ? 'شرح جديد' : 'New'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else
                for (final r in _rows)
                  _ListRow(
                    leading: Icon(
                      Icons.play_circle_outline,
                      size: 18,
                      color: (r['video_url'] ?? '').toString().isNotEmpty ? Colors.green : cs.outline,
                      semanticLabel: (r['video_url'] ?? '').toString().isNotEmpty
                          ? (ar ? 'فيه فيديو' : 'has video')
                          : (ar ? 'بدون فيديو' : 'no video'),
                    ),
                    title: '${ar ? r['title_ar'] : r['title_en']}',
                    subtitle: '${r['screen_key']}${r['is_active'] == true ? '' : ' · off'}',
                    selected: _editing && _id != null && _id == r['id'],
                    onEdit: () => _open(r),
                    onDelete: () => _remove(r),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminCard(
          key: _editorKey,
          child: !_editing
              ? Text(
                  ar
                      ? 'اختر شرحاً لتعديله، أو أضف شرحاً جديداً. الشرح بيظهر للمستخدم من زر «!» في كل شاشة، والمساعد الذكي بيستخدم نفس الخطوات.'
                      : 'Pick a tutorial to edit or add a new one. Users see it from the "!" button on each screen.',
                  style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                )
              : _editor(ar),
        ),
      ],
    );
  }

  Widget _editor(bool ar) {
    final videoUrl = _video.text;
    final preview = videoUrl.startsWith('/static/') ? Env.resolveMedia(videoUrl) : null;
    final canSave = !_busy && _titleAr.text.trim().isNotEmpty && _titleEn.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _id != null ? (ar ? 'تعديل الشرح' : 'Edit tutorial') : (ar ? 'شرح جديد' : 'New tutorial'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              tooltip: ar ? 'إغلاق' : 'Close',
              onPressed: () => setState(() => _editing = false),
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
        AdminLabel(ar ? 'الشاشة' : 'Screen'),
        DropdownButtonFormField<String>(
          key: ValueKey('screen-$_screen'),
          initialValue: _screenKeys.contains(_screen) ? _screen : null,
          isExpanded: true,
          decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
          items: [
            for (final k in _screenKeys)
              DropdownMenuItem(value: k, child: Text(k, textDirection: TextDirection.ltr)),
          ],
          onChanged: (v) => setState(() => _screen = v ?? _screen),
        ),
        const SizedBox(height: 12),
        AdminField(
          label: ar ? 'الترتيب' : 'Order',
          controller: _order,
          keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
          textDirection: TextDirection.ltr,
        ),
        _check(context, _active, ar ? 'ظاهر للمستخدمين' : 'Visible to users',
            (v) => setState(() => _active = v)),
        const SizedBox(height: 8),
        AdminField(label: ar ? 'العنوان (عربي)' : 'Title (Arabic)', controller: _titleAr, textDirection: TextDirection.rtl),
        const SizedBox(height: 12),
        AdminField(label: ar ? 'العنوان (إنجليزي)' : 'Title (English)', controller: _titleEn, textDirection: TextDirection.ltr),
        const SizedBox(height: 12),
        AdminField(label: ar ? 'شرح مختصر (عربي)' : 'Summary (Arabic)', controller: _sumAr, maxLines: 2, textDirection: TextDirection.rtl),
        const SizedBox(height: 12),
        AdminField(label: ar ? 'شرح مختصر (إنجليزي)' : 'Summary (English)', controller: _sumEn, maxLines: 2, textDirection: TextDirection.ltr),
        const SizedBox(height: 12),
        AdminField(
          label: ar ? 'الخطوات (عربي) - خطوة في كل سطر' : 'Steps (Arabic) - one per line',
          controller: _stepsAr,
          maxLines: 5,
          keyboardType: TextInputType.multiline,
          textDirection: TextDirection.rtl,
        ),
        const SizedBox(height: 12),
        AdminField(
          label: ar ? 'الخطوات (إنجليزي) - خطوة في كل سطر' : 'Steps (English) - one per line',
          controller: _stepsEn,
          maxLines: 5,
          keyboardType: TextInputType.multiline,
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 12),
        AdminField(
          label: ar
              ? 'رابط الفيديو (يوتيوب أو فيميو أو أي رابط https)، أو ارفع ملف'
              : 'Video link (YouTube, Vimeo or any https URL), or upload a file',
          controller: _video,
          hint: 'https://www.youtube.com/watch?v=...',
          keyboardType: TextInputType.url,
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Tooltip(
              message: _id == null ? (ar ? 'احفظ الشرح الأول' : 'Save first') : '',
              child: OutlinedButton.icon(
                onPressed: (_id == null || _busy) ? null : _uploadVideo,
                icon: const Icon(Icons.upload, size: 16),
                label: Text(ar ? 'رفع فيديو (MP4/WebM حتى 80 ميجا)' : 'Upload video (MP4/WebM, 80 MB)'),
              ),
            ),
            if (videoUrl.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => setState(() => _video.text = ''),
                icon: const Icon(Icons.close, size: 16),
                label: Text(ar ? 'إزالة الفيديو' : 'Remove video'),
              ),
            // No in-app video player is bundled; the uploaded file opens in the
            // system player instead of the web's inline <video>.
            if (preview != null)
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse(preview), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.play_circle_outline, size: 16),
                label: Text(context.l('Play video', 'تشغيل الفيديو')),
              ),
          ],
        ),
        const SizedBox(height: 12),
        AdminNoticeView(notice: _msg),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            style: _primary(context),
            onPressed: canSave ? _save : null,
            icon: _spinnerOr(_busy, Icons.save_outlined),
            label: Text(ar ? 'حفظ الشرح' : 'Save tutorial'),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── Sponsored products ─────────────────────────────

const _categories = [
  ('fertilizer', 'أسمدة', 'Fertilizer'),
  ('pesticide', 'مبيدات', 'Pesticide'),
  ('seeds', 'تقاوي', 'Seeds'),
  ('irrigation', 'مستلزمات ري', 'Irrigation'),
  ('equipment', 'معدات', 'Equipment'),
  ('other', 'أخرى', 'Other'),
];

class SponsoredManager extends StatefulWidget {
  const SponsoredManager({super.key});

  @override
  State<SponsoredManager> createState() => _SponsoredManagerState();
}

class _SponsoredManagerState extends State<SponsoredManager> {
  List<Json> _rows = const [];
  bool _editing = false;
  int? _id;
  final _nameAr = TextEditingController();
  final _nameEn = TextEditingController();
  final _brand = TextEditingController();
  String _category = 'fertilizer';
  final _descAr = TextEditingController();
  final _descEn = TextEditingController();
  final _keywords = TextEditingController();
  final _link = TextEditingController();
  final _priority = TextEditingController();
  bool _active = true;
  String _imageUrl = '';
  bool _busy = false;
  AdminNotice? _msg;
  final _editorKey = GlobalKey();

  AdminRepository get _repo => context.read<AdminRepository>();

  @override
  void initState() {
    super.initState();
    for (final c in [_nameAr, _nameEn, _link]) {
      c.addListener(_rebuild);
    }
    _load();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_nameAr, _nameEn, _brand, _descAr, _descEn, _keywords, _link, _priority]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await _repo.sponsored();
      if (mounted) setState(() => _rows = d);
    } catch (_) {
      if (mounted) setState(() => _rows = const []);
    }
  }

  void _open(Json? r) {
    setState(() {
      _msg = null;
      _editing = true;
      _id = (r?['id'] as num?)?.toInt();
      _nameAr.text = '${r?['name_ar'] ?? ''}';
      _nameEn.text = '${r?['name_en'] ?? ''}';
      _brand.text = '${r?['brand'] ?? ''}';
      _category = '${r?['category'] ?? 'fertilizer'}';
      _descAr.text = '${r?['description_ar'] ?? ''}';
      _descEn.text = '${r?['description_en'] ?? ''}';
      _keywords.text = '${r?['keywords'] ?? ''}';
      _link.text = '${r?['link_url'] ?? ''}';
      _priority.text = '${r?['priority'] ?? 0}';
      _active = r == null ? true : r['is_active'] == true || r['is_active'] == 1;
      _imageUrl = '${r?['image_url'] ?? ''}';
    });
    _reveal(_editorKey);
  }

  Future<void> _save() async {
    final ar = context.isArabic;
    setState(() {
      _busy = true;
      _msg = null;
    });
    final link = _link.text.trim();
    final body = <String, dynamic>{
      'name_ar': _nameAr.text,
      'name_en': _nameEn.text,
      'brand': _brand.text,
      'category': _category,
      'description_ar': _descAr.text,
      'description_en': _descEn.text,
      'keywords': _keywords.text,
      'link_url': link.isEmpty ? null : link,
      'priority': jsNumber(_priority.text),
      'is_active': _active,
    };
    try {
      if (_id != null) {
        await _repo.updateSponsored(_id!, body);
      } else {
        final res = await _repo.createSponsored(body);
        if (mounted) setState(() => _id = (res['id'] as num?)?.toInt());
      }
      if (mounted) {
        setState(() => _msg = AdminNotice.ok(
            ar ? 'تم الحفظ. يمكنك الآن رفع صورة المنتج.' : 'Saved. You can now upload the product image.'));
      }
      _load();
    } catch (e) {
      if (mounted) setState(() => _msg = AdminNotice.error(adminErrText(context, e)));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _uploadImage() async {
    final ar = context.isArabic;
    final id = _id;
    if (id == null) return;
    final file = await _pickMultipart(const ['png', 'jpg', 'jpeg', 'webp']);
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await _repo.uploadSponsoredImage(id, file);
      if (!mounted) return;
      setState(() {
        _imageUrl = '${res['image_url'] ?? ''}';
        _msg = AdminNotice.ok(ar ? 'تم رفع الصورة.' : 'Image uploaded.');
      });
      _load();
    } catch (e) {
      if (mounted) setState(() => _msg = AdminNotice.error(adminErrText(context, e)));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove(Json r) async {
    final ar = context.isArabic;
    if (!await adminConfirm(context, ar ? 'حذف «${r['name_ar']}»؟' : 'Delete "${r['name_en']}"?')) {
      return;
    }
    try {
      final id = (r['id'] as num).toInt();
      await _repo.deleteSponsored(id);
      if (mounted && _editing && _id == id) setState(() => _editing = false);
      _load();
    } catch (e) {
      if (mounted) setState(() => _msg = AdminNotice.error(adminErrText(context, e)));
    }
  }

  Widget _thumb(String url, double size) {
    final cs = Theme.of(context).colorScheme;
    final box = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    if (url.isEmpty) return box;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.network(
        Env.resolveMedia(url),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => box,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: AdminHeading(ar ? 'المنتجات الراعية' : 'Sponsored products', size: 16)),
                  OutlinedButton.icon(
                    onPressed: () => _open(null),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(ar ? 'منتج جديد' : 'New'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                ar
                    ? 'المستشار الذكي بيقترح المنتج لما سؤال المستخدم يطابق كلماته المفتاحية، ويظهر عليه وسم «إعلان».'
                    : 'The AI advisor suggests a product when the question matches its keywords, labelled "Sponsored".',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              if (_rows.isEmpty)
                Text(ar ? 'لا توجد منتجات بعد.' : 'No products yet.',
                    style: TextStyle(color: cs.onSurfaceVariant)),
              for (final r in _rows)
                _ListRow(
                  leading: _thumb('${r['image_url'] ?? ''}', 40),
                  title: '${ar ? r['name_ar'] : r['name_en']}',
                  subtitle:
                      '${r['brand'] ?? ''}${r['is_active'] == true ? '' : (ar ? ' · متوقف' : ' · off')}',
                  selected: _editing && _id != null && _id == r['id'],
                  onEdit: () => _open(r),
                  onDelete: () => _remove(r),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminCard(
          key: _editorKey,
          child: !_editing
              ? Text(
                  ar ? 'اختر منتجاً لتعديله أو أضف منتجاً جديداً.' : 'Pick a product to edit or add a new one.',
                  style: TextStyle(color: cs.onSurfaceVariant),
                )
              : _editor(ar),
        ),
      ],
    );
  }

  Widget _editor(bool ar) {
    final link = _link.text;
    final canSave = !_busy && _nameAr.text.trim().isNotEmpty && _nameEn.text.trim().isNotEmpty;
    final cats = [for (final c in _categories) c.$1];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminField(label: ar ? 'الاسم (عربي)' : 'Name (Arabic)', controller: _nameAr, textDirection: TextDirection.rtl),
        const SizedBox(height: 12),
        AdminField(label: ar ? 'الاسم (إنجليزي)' : 'Name (English)', controller: _nameEn, textDirection: TextDirection.ltr),
        const SizedBox(height: 12),
        AdminField(label: ar ? 'الشركة / الماركة' : 'Brand', controller: _brand),
        const SizedBox(height: 12),
        AdminLabel(ar ? 'النوع' : 'Category'),
        DropdownButtonFormField<String>(
          key: ValueKey('cat-$_category'),
          initialValue: cats.contains(_category) ? _category : null,
          isExpanded: true,
          decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
          items: [
            for (final c in _categories) DropdownMenuItem(value: c.$1, child: Text(ar ? c.$2 : c.$3)),
          ],
          onChanged: (v) => setState(() => _category = v ?? _category),
        ),
        const SizedBox(height: 12),
        AdminField(label: ar ? 'الوصف (عربي)' : 'Description (Arabic)', controller: _descAr, maxLines: 3, textDirection: TextDirection.rtl),
        const SizedBox(height: 12),
        AdminField(label: ar ? 'الوصف (إنجليزي)' : 'Description (English)', controller: _descEn, maxLines: 3, textDirection: TextDirection.ltr),
        const SizedBox(height: 12),
        AdminField(
          label: ar
              ? 'كلمات مفتاحية (مفصولة بفاصلة): المحاصيل والمشاكل اللي المنتج بيحلها'
              : 'Keywords (comma separated): crops and problems it addresses',
          controller: _keywords,
          hint: ar ? 'طماطم, اصفرار, نقص نيتروجين, NPK' : 'tomato, yellowing, nitrogen, NPK',
        ),
        const SizedBox(height: 12),
        AdminField(
          label: ar ? 'رابط المنتج (https)' : 'Product link (https)',
          controller: _link,
          hint: 'https://',
          keyboardType: TextInputType.url,
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 12),
        AdminField(
          label: ar ? 'الأولوية (الأعلى يظهر أولاً)' : 'Priority (higher first)',
          controller: _priority,
          keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _check(context, _active, ar ? 'مفعّل' : 'Active', (v) => setState(() => _active = v)),
            OutlinedButton.icon(
              onPressed: (_id == null || _busy) ? null : _uploadImage,
              icon: const Icon(Icons.upload, size: 16),
              label: Text(ar ? 'صورة المنتج' : 'Product image'),
            ),
            if (_imageUrl.isNotEmpty) _thumb(_imageUrl, 48),
            if (RegExp(r'^https://').hasMatch(link))
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(ar ? 'فتح الرابط' : 'Open link'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        AdminNoticeView(notice: _msg),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            style: _primary(context),
            onPressed: canSave ? _save : null,
            icon: _spinnerOr(_busy, Icons.save_outlined),
            label: Text(ar ? 'حفظ المنتج' : 'Save product'),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── AI & payment settings ─────────────────────────────

class AISettingsPanel extends StatefulWidget {
  const AISettingsPanel({super.key});

  @override
  State<AISettingsPanel> createState() => _AISettingsPanelState();
}

class _AISettingsPanelState extends State<AISettingsPanel> {
  Json? _form;
  bool _enabled = false;
  final _model = TextEditingController();
  final _cost = TextEditingController();
  final _handle = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;
  AdminNotice? _msg;

  AdminRepository get _repo => context.read<AdminRepository>();

  @override
  void initState() {
    super.initState();
    _repo.aiSettings().then((f) {
      if (mounted) _apply(f);
    }).catchError((Object e) {
      if (mounted) setState(() => _msg = AdminNotice.error(adminErrText(context, e)));
    });
  }

  @override
  void dispose() {
    for (final c in [_model, _cost, _handle, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  void _apply(Json f) {
    setState(() {
      _form = f;
      _enabled = f['premium_ai_enabled'] == true || f['premium_ai_enabled'] == 1;
      _model.text = '${f['premium_ai_model'] ?? ''}';
      _cost.text = f['premium_ai_cost'] == null ? '' : '${f['premium_ai_cost']}';
      _handle.text = '${f['instapay_handle'] ?? ''}';
      _phone.text = '${f['instapay_phone'] ?? ''}';
    });
  }

  Future<void> _save() async {
    final ar = context.isArabic;
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final res = await _repo.saveAiSettings({
        ...?_form,
        'premium_ai_enabled': _enabled,
        'premium_ai_model': _model.text,
        'premium_ai_cost': jsNumber(_cost.text),
        'instapay_handle': _handle.text,
        'instapay_phone': _phone.text,
      });
      if (!mounted) return;
      _apply(res);
      setState(() => _msg = AdminNotice.ok(ar ? 'تم حفظ الإعدادات.' : 'Settings saved.'));
    } catch (e) {
      if (mounted) setState(() => _msg = AdminNotice.error(adminErrText(context, e)));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final cs = Theme.of(context).colorScheme;
    if (_form == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AdminCard(
            child: _msg != null
                ? AdminNoticeView(notice: _msg)
                : const Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }
    final small = TextStyle(fontSize: 12, color: cs.onSurfaceVariant);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminHeading(ar ? 'النموذج المتقدم للمستشار الذكي' : 'Premium model for the AI advisor', size: 16),
              const SizedBox(height: 6),
              Text(
                ar
                    ? 'لما يكون مفعّل، المستخدم يقدر يختار «النموذج المتقدم» في المستشار الذكي ويتخصم عليه السعر ده بدل السعر العادي.'
                    : 'When on, users can pick the "Advanced model" in the AI advisor and pay this price instead of the normal one.',
                style: small,
              ),
              _check(context, _enabled, ar ? 'تفعيل النموذج المتقدم' : 'Enable the premium model',
                  (v) => setState(() => _enabled = v)),
              AdminField(
                label: ar ? 'اسم النموذج (OpenRouter)' : 'Model id (OpenRouter)',
                controller: _model,
                hint: 'provider/model-name',
                textDirection: TextDirection.ltr,
              ),
              const SizedBox(height: 12),
              AdminField(
                label: ar ? 'السعر بالرصيد لكل رسالة' : 'Credits per message',
                controller: _cost,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminHeading(ar ? 'بيانات الشحن (إنستاباي)' : 'Top-up details (InstaPay)', size: 16),
              const SizedBox(height: 6),
              Text(ar ? 'بتظهر للمستخدمين في شاشة الفواتير.' : 'Shown to users on the billing screen.', style: small),
              const SizedBox(height: 8),
              AdminField(
                label: ar ? 'عنوان إنستاباي' : 'InstaPay handle',
                controller: _handle,
                hint: 'name@instapay',
                textDirection: TextDirection.ltr,
              ),
              const SizedBox(height: 12),
              AdminField(
                label: ar ? 'رقم التحويل' : 'Transfer number',
                controller: _phone,
                hint: '+20 1xx xxx xxxx',
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminNoticeView(notice: _msg),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            style: _primary(context),
            onPressed: _busy ? null : _save,
            icon: _spinnerOr(_busy, Icons.check_circle_outline),
            label: Text(ar ? 'حفظ الإعدادات' : 'Save settings'),
          ),
        ),
      ],
    );
  }
}
