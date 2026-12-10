import 'dart:async';

import 'package:dio/dio.dart' show MultipartFile;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/config/app_config.dart';
import '../../core/config/app_themes.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/image_guards.dart';

/// Port of the web `components/PaymentCheckout.jsx` (billing tab).
///
/// Step 1 shows the InstaPay / wallet number and handle from `/app-config`
/// with copy buttons. Step 2 uploads the receipt to
/// `POST /admin/payments/upload?amount&method&sender_number&reference_number`
/// (multipart field `file`); the history comes from `/admin/payments/mine`.
/// Credits are only ever added server-side, after an admin approves.
///
/// The web "Bank transfer" tab shows hard-coded placeholder account details,
/// so it is intentionally not ported.
class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

const _defaultPhone = '+20 111 611 4118';
const _creditsPerEgp = 10;

class _Picked {
  const _Picked(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

class _BillingScreenState extends State<BillingScreen> {
  final _amount = TextEditingController();
  final _sender = TextEditingController();
  final _reference = TextEditingController();

  _Picked? _file;
  ({bool err, String text})? _status;
  String _copied = '';
  Timer? _copiedTimer;
  bool _submitting = false;
  String _phone = _defaultPhone;
  String _handle = '';
  List<Map<String, dynamic>> _history = const [];

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
    final api = context.read<ApiClient>();
    AppConfig.load(api).then((cfg) {
      if (!mounted) return;
      setState(() {
        _phone = cfg.instapayPhone.isNotEmpty ? cfg.instapayPhone : _defaultPhone;
        _handle = cfg.instapayHandle;
      });
    });
    _loadHistory();
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _amount.dispose();
    _sender.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final res = await context.read<ApiClient>().get('/admin/payments/mine');
      if (!mounted || res is! List) return;
      setState(() => _history = res.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
    } catch (_) {}
  }

  void _copy(String value, String key) {
    Clipboard.setData(ClipboardData(text: value.replaceAll(RegExp(r'\s+'), '')));
    _copiedTimer?.cancel();
    setState(() => _copied = key);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = '');
    });
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp', 'pdf'],
      withData: true,
    );
    final f = (res == null || res.files.isEmpty) ? null : res.files.first;
    if (f == null || f.bytes == null) return;
    setState(() {
      _file = _Picked(f.name, f.bytes!);
      _status = null;
    });
  }

  /// Web `shrinkImage`: images (not GIF) of 900 KB or more are re-encoded
  /// as JPEG with the longest edge ≤ 1800 px; PDFs and small files are sent
  /// untouched.
  _Picked _shrink(_Picked f) {
    final mime = sniffImageMime(f.bytes, fallback: '');
    if (!mime.startsWith('image/') || mime == 'image/gif' || f.bytes.length < 900 * 1024) return f;
    try {
      final out = shrinkReceipt(f.bytes);
      if (identical(out, f.bytes)) return f;
      final base = f.name.isEmpty ? 'receipt' : f.name.replaceFirst(RegExp(r'\.\w+$'), '');
      return _Picked('$base.jpg', out);
    } catch (_) {
      return f;
    }
  }

  static String _num(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  Future<void> _upload() async {
    final needFile = context.l('Choose the receipt image first.', 'اختار صورة الإيصال الأول.');
    final needAmount = context.l('Enter the amount you sent.', 'اكتب المبلغ اللي حوّلته.');
    final sent = context.l(
      'Receipt uploaded! Credits are added once an admin approves it - you will get a notification.',
      'تم رفع الإيصال! هيتم إضافة الرصيد بعد موافقة الإدارة، وهيوصلك إشعار.',
    );
    if (_file == null) {
      setState(() => _status = (err: true, text: needFile));
      return;
    }
    final value = double.tryParse(_amount.text.replaceAll(RegExp(r'[^\d.]'), ''));
    if (value == null || value.isNaN || value <= 0) {
      setState(() => _status = (err: true, text: needAmount));
      return;
    }
    setState(() {
      _submitting = true;
      _status = null;
    });
    final api = context.read<ApiClient>();
    try {
      final upload = _shrink(_file!);
      await api.upload(
        '/admin/payments/upload',
        query: {
          'amount': _num(value),
          'method': 'InstaPay',
          'sender_number': _sender.text,
          'reference_number': _reference.text,
        },
        files: {'file': MultipartFile.fromBytes(upload.bytes, filename: upload.name)},
      );
      if (!mounted) return;
      setState(() {
        _status = (err: false, text: sent);
        _file = null;
        _amount.clear();
        _sender.clear();
        _reference.clear();
      });
      _loadHistory();
    } catch (e) {
      if (mounted) setState(() => _status = (err: true, text: '$e'));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final credits = ((double.tryParse(_amount.text) ?? 0) * _creditsPerEgp).floor().clamp(0, 1 << 31);

    Widget card({required Widget child}) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: child,
        );

    Widget stepTitle(String n, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.leaf.withValues(alpha: 0.2), shape: BoxShape.circle),
              child: Text(n, style: TextStyle(color: p.leaf, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold))),
          ]),
        );

    Widget copyBtn(String value, String k) {
      final on = _copied == k;
      return Material(
        color: on ? p.leaf : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: on ? BorderSide.none : BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _copy(value, k),
          child: Tooltip(
            message: context.l('Copy', 'نسخ'),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(on ? Icons.check_circle : Icons.copy, size: 18, color: on ? Colors.white : scheme.onSurfaceVariant),
            ),
          ),
        ),
      );
    }

    Widget ltr(String text, TextStyle? style) =>
        Text(text, textDirection: TextDirection.ltr, style: style, overflow: TextOverflow.ellipsis);

    InputDecoration deco(String label, {String? hint}) => InputDecoration(
          labelText: label,
          hintText: hint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          isDense: true,
        );

    final statusLabels = {
      'Pending': context.l('Under review', 'قيد المراجعة'),
      'Approved': context.l('Approved', 'تمت الموافقة'),
      'Rejected': context.l('Rejected', 'مرفوض'),
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Text(
          context.l('Top up AI credits', 'شحن رصيد الذكاء الاصطناعي'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          context.l('Recharge your balance and use every smart-farm tool.', 'اشحن رصيدك واستخدم كل أدوات المزرعة الذكية.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: p.leaf, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 20),
        // ── Step 1: transfer ──
        card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            stepTitle('1', context.l('Transfer the amount', 'حوّل المبلغ')),
            Text(
              context.l(
                'Send the amount you choose via InstaPay or Vodafone Cash to this number:',
                'حوّل المبلغ اللي تختاره عن طريق إنستاباي أو فودافون كاش على الرقم ده:',
              ),
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.sand.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.06 : 0.6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.l('Official transfer number', 'رقم التحويل الرسمي'),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: scheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: ltr(_phone, TextStyle(
                        fontSize: 26,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w900,
                        color: p.accent,
                      )),
                    ),
                  ),
                  const SizedBox(width: 12),
                  copyBtn(_phone, 'phone'),
                ]),
                if (_handle.isNotEmpty) ...[
                  const Divider(height: 28),
                  Text(context.l('InstaPay address', 'عنوان إنستاباي'),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: ltr(_handle, const TextStyle(fontSize: 18, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 12),
                    copyBtn(_handle, 'handle'),
                  ]),
                ],
                if (_copied.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(context.l('Copied', 'تم النسخ'),
                      style: TextStyle(fontSize: 12, color: p.leaf, fontWeight: FontWeight.bold)),
                ],
              ]),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.accent.withValues(alpha: 0.2)),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline, size: 18, color: p.accentStrong),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.l(
                      'Take a screenshot of the successful transfer page - you need it in the next step.',
                      'خد سكرين شوت لصفحة نجاح التحويل، هتحتاجها في الخطوة الجاية.',
                    ),
                    style: TextStyle(fontSize: 12, color: p.accentStrong, fontWeight: FontWeight.w500, height: 1.5),
                  ),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 20),
        // ── Step 2: receipt ──
        card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            stepTitle('2', context.l('Confirm the transfer', 'أكّد التحويل')),
            Text(
              context.l(
                'Upload the receipt; credits are added after an admin reviews it.',
                'ارفع صورة إيصال التحويل وسيتم إضافة الرصيد بعد مراجعة الإدارة.',
              ),
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              textDirection: TextDirection.ltr,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: deco(context.l('Amount sent (EGP)', 'المبلغ المحوّل (جنيه)')),
            ),
            if (credits > 0)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 4, start: 4),
                child: Text.rich(TextSpan(children: [
                  const TextSpan(text: '= '),
                  TextSpan(text: '$credits', locale: const Locale('en')),
                  TextSpan(text: ' ${context.l('credits', 'رصيد')}'),
                ]), style: TextStyle(color: p.leaf, fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _sender,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.phone,
              decoration: deco(context.l('Number you sent from', 'الرقم اللي حوّلت منه'), hint: '01xxxxxxxxx'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reference,
              textDirection: TextDirection.ltr,
              decoration: deco(context.l('Transaction ID (optional)', 'رقم العملية (اختياري)')),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickFile,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                constraints: const BoxConstraints(minHeight: 170),
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: _file != null ? p.leaf.withValues(alpha: 0.05) : scheme.surfaceContainerHighest.withValues(alpha: 0.3),
                  border: Border.all(color: _file != null ? p.leaf : scheme.outlineVariant, width: 2),
                ),
                child: _file != null
                    ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.check_circle, size: 36, color: p.leaf),
                        const SizedBox(height: 8),
                        Text(_file!.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text(
                          '${(_file!.bytes.length / 1024 / 1024).toStringAsFixed(2)} MB • ${context.l('Click to replace', 'اضغط للتغيير')}',
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ])
                    : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.cloud_upload_outlined, size: 48, color: scheme.onSurfaceVariant.withValues(alpha: 0.5)),
                        const SizedBox(height: 10),
                        Text(context.l('Click or drag the receipt here', 'اضغط أو اسحب صورة الإيصال هنا'),
                            textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(context.l('JPG, PNG, WEBP or PDF - up to 8 MB', 'JPG أو PNG أو WEBP أو PDF - حتى 8 ميجا'),
                            textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                      ]),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _submitting ? null : _upload,
                icon: _submitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.credit_card),
                label: Text(
                  _submitting ? context.l('Uploading...', 'جارِ الرفع...') : context.l('Submit for review', 'إرسال للمراجعة'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ),
            if (_status != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _status!.err ? scheme.errorContainer : p.leaf.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _status!.text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: _status!.err ? scheme.onErrorContainer : p.leafStrong,
                  ),
                ),
              ),
          ]),
        ),
        if (_history.isNotEmpty) ...[
          const SizedBox(height: 20),
          card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.l('My payments', 'مدفوعاتي'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              for (final (i, pay) in _history.indexed) ...[
                if (i > 0) const Divider(height: 1),
                _historyRow(pay, statusLabels),
              ],
            ]),
          ),
        ],
      ],
    );
  }

  Widget _historyRow(Map<String, dynamic> pay, Map<String, String> statusLabels) {
    final status = '${pay['status'] ?? ''}';
    final (icon, tone) = switch (status) {
      'Approved' => (Icons.check_circle, Colors.green.shade600),
      'Rejected' => (Icons.cancel_outlined, Colors.red.shade400),
      _ => (Icons.schedule, Colors.amber.shade700),
    };
    final amount = pay['amount'] is num ? _num((pay['amount'] as num).toDouble()) : '${pay['amount'] ?? ''}';
    String date = '';
    final d = DateTime.tryParse('${pay['date'] ?? ''}');
    if (d != null) {
      date = DateFormat(context.isArabic ? 'd/M/yyyy' : 'dd/MM/yyyy', 'en').format(d.toLocal());
    }
    final muted = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Icon(icon, size: 16, color: tone),
        const SizedBox(width: 10),
        Text.rich(TextSpan(children: [
          TextSpan(text: amount),
          TextSpan(text: ' ${context.l('EGP', 'جنيه')}'),
        ]), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(width: 10),
        Flexible(child: Text('${pay['method'] ?? ''}', style: muted, overflow: TextOverflow.ellipsis)),
        const Spacer(),
        Text(statusLabels[status] ?? status, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tone)),
        const SizedBox(width: 10),
        Text(date, style: muted, textDirection: TextDirection.ltr),
      ]),
    );
  }
}
