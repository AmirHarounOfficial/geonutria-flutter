import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:share_plus/share_plus.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/localization/web_t.dart';
import '../data/admin_repository.dart';
import 'admin_common.dart';

/// Web `AdminApprovalsView`: pending InstaPay/transfer top-ups.
class AdminApprovalsView extends StatefulWidget {
  const AdminApprovalsView({super.key});

  @override
  State<AdminApprovalsView> createState() => _AdminApprovalsViewState();
}

class _AdminApprovalsViewState extends State<AdminApprovalsView> {
  List<Json> _pending = const [];
  bool _refreshing = false;
  int? _busyId;

  AdminRepository get _repo => context.read<AdminRepository>();

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _refreshing = true);
    try {
      final data = await _repo.pendingPayments();
      if (mounted) setState(() => _pending = data);
    } catch (e) {
      debugPrint('admin pending: $e');
    }
    if (mounted) setState(() => _refreshing = false);
  }

  Future<void> _action(int billingId, String action) async {
    final ar = context.isArabic;
    if (action == 'Rejected' &&
        !await adminConfirm(
          context,
          ar ? 'رفض هذا التحويل؟ هيوصل للمستخدم إشعار بالرفض.' : 'Reject this transfer? The user will be notified.',
        )) {
      return;
    }
    setState(() => _busyId = billingId);
    try {
      await _repo.setPaymentStatus(billingId, action);
      if (mounted) {
        setState(() => _pending = _pending.where((p) => p['id'] != billingId).toList());
      }
    } catch (e) {
      debugPrint('admin payment status: $e');
      if (mounted) {
        await adminAlert(context, ar ? 'تعذر تحديث حالة الدفع.' : 'Failed to process payment status.');
      }
    }
    if (mounted) setState(() => _busyId = null);
  }

  String _fmtDate(Object? d) {
    final dt = DateTime.tryParse('${d ?? ''}');
    if (dt == null) return '${d ?? ''}';
    final f = DateFormat.yMMMd(context.isArabic ? 'ar' : 'en_GB').add_jm()
      ..useNativeDigits = false;
    return f.format(dt.toLocal());
  }

  String _fmtAmount(Object? v) {
    final n = v is num ? v : num.tryParse('${v ?? ''}');
    if (n == null) return 'NaN';
    return NumberFormat('#,##0.###', 'en_US').format(n);
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    return RefreshIndicator(
      onRefresh: _fetch,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(child: AdminHeading(ar ? 'تحويلات بانتظار المراجعة' : 'Pending top-up approvals')),
              AdminRefreshButton(onPressed: _fetch, busy: _refreshing, label: ar ? 'تحديث' : 'Refresh'),
            ],
          ),
          const SizedBox(height: 12),
          if (_pending.isEmpty)
            Text(
              ar ? 'لا توجد تحويلات بانتظار المراجعة.' : 'No pending approvals.',
              style: TextStyle(color: cs.onSurfaceVariant),
            )
          else
            for (final item in _pending) _card(item, ar, cs, p),
        ],
      ),
    );
  }

  Widget _card(Json item, bool ar, ColorScheme cs, AppPalette p) {
    final id = (item['id'] as num?)?.toInt();
    final user = item['user'] is Map ? item['user'] as Map : const {};
    final busy = id != null && _busyId == id;
    final hasReceipt = (item['transfer_screenshot_path'] ?? '').toString().isNotEmpty;
    final sender = (item['sender_number'] ?? '').toString();
    final ref = (item['reference_number'] ?? '').toString();
    final credits = item['credits_requested'];
    final mono = const TextStyle(fontFamily: 'monospace');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: '${user['name'] ?? ''} ',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                TextSpan(
                  text: '(${user['email'] ?? ''})',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              ]),
            ),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: ar ? 'المبلغ: ' : 'Amount: '),
                TextSpan(text: _fmtAmount(item['amount']), style: const TextStyle(fontWeight: FontWeight.bold)),
                TextSpan(text: ' ${ar ? 'جنيه' : 'EGP'}'),
                if (credits != null && credits != 0 && credits != '') ...[
                  TextSpan(text: ' · ${ar ? 'الرصيد المطلوب: ' : 'Credits: '}'),
                  TextSpan(text: '$credits', style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
                TextSpan(text: ' · ${item['payment_method'] ?? ''}'),
              ]),
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(children: [
                if (sender.isNotEmpty) ...[
                  TextSpan(text: ar ? 'حوّل من: ' : 'From: '),
                  TextSpan(text: sender, style: mono),
                  const TextSpan(text: ' · '),
                ],
                if (ref.isNotEmpty) ...[
                  TextSpan(text: ar ? 'رقم العملية: ' : 'Ref: '),
                  TextSpan(text: ref, style: mono),
                  const TextSpan(text: ' · '),
                ],
                TextSpan(text: _fmtDate(item['payment_date'])),
              ]),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            if (hasReceipt && id != null)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.blue,
                  side: BorderSide(color: Colors.blue.withValues(alpha: 0.5)),
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: () => showReceiptViewer(context, id),
                icon: const Icon(Icons.image_outlined, size: 16),
                label: Text(ar ? 'عرض الإيصال' : 'View receipt'),
              )
            else
              Text(
                ar ? 'لم يُرفع إيصال' : 'No receipt uploaded',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            const SizedBox(height: 8),
            if (id != null)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: p.leaf, minimumSize: const Size.fromHeight(44)),
                      onPressed: busy ? null : () => _action(id, 'Approved'),
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: Text(ar ? 'موافقة' : 'Approve'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.red.shade600,
                        minimumSize: const Size.fromHeight(44),
                      ),
                      onPressed: busy ? null : () => _action(id, 'Rejected'),
                      icon: const Icon(Icons.cancel_outlined, size: 16),
                      label: Text(ar ? 'رفض' : 'Reject'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Web `ReceiptViewer`: the private receipt fetched with the admin token
/// (`ApiClient.getBytes`) and shown as an image, or as a PDF note with a
/// download (share) action, since the app has no in-app PDF renderer.
Future<void> showReceiptViewer(BuildContext context, int billingId) {
  final repo = context.read<AdminRepository>();
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.7),
    builder: (_) => RepositoryProvider.value(
      value: repo,
      child: _ReceiptDialog(billingId: billingId),
    ),
  );
}

class _ReceiptDialog extends StatefulWidget {
  const _ReceiptDialog({required this.billingId});
  final int billingId;

  @override
  State<_ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<_ReceiptDialog> {
  Uint8List? _bytes;
  String _type = '';
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ar = context.isArabic;
    try {
      final res = await context.read<AdminRepository>().receipt(widget.billingId);
      final data = res.data;
      if (data == null) throw const AppException('');
      final bytes = Uint8List.fromList(data);
      var type = res.headers.value('content-type') ?? '';
      if (type.isEmpty && bytes.length > 4 && String.fromCharCodes(bytes.sublist(0, 4)) == '%PDF') {
        type = 'application/pdf';
      }
      if (mounted) {
        setState(() {
          _bytes = bytes;
          _type = type;
        });
      }
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.statusCode == 404
          ? (ar ? 'الإيصال غير موجود.' : 'Receipt not found.')
          : e.statusCode != null
              ? 'HTTP ${e.statusCode}'
              : (e.message.isNotEmpty ? e.message : (ar ? 'تعذر تحميل الإيصال.' : 'Could not load the receipt.')));
    } catch (e) {
      if (mounted) setState(() => _error = ar ? 'تعذر تحميل الإيصال.' : 'Could not load the receipt.');
    }
  }

  bool get _isPdf => _type.contains('pdf');

  Future<void> _download() async {
    final b = _bytes;
    if (b == null) return;
    final name = 'receipt-${widget.billingId}${_isPdf ? '.pdf' : ''}';
    await Share.shareXFiles([
      XFile.fromData(b, mimeType: _type.isEmpty ? null : _type, name: name),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final cs = Theme.of(context).colorScheme;
    Widget body;
    if (_error.isNotEmpty) {
      body = Text(_error, style: const TextStyle(color: Colors.red));
    } else if (_bytes == null) {
      body = const CircularProgressIndicator();
    } else if (_isPdf) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.picture_as_pdf_outlined, size: 64, color: Colors.red),
          const SizedBox(height: 12),
          Text(
            context.l(
              'This receipt is a PDF. Download it to view.',
              'الإيصال ملف PDF. حمّله لعرضه.',
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _download,
            icon: const Icon(Icons.download),
            label: Text(ar ? 'تحميل' : 'Download'),
          ),
        ],
      );
    } else {
      body = InteractiveViewer(
        child: Image.memory(
          _bytes!,
          fit: BoxFit.contain,
          semanticLabel: ar ? 'إيصال التحويل' : 'Transfer receipt',
          errorBuilder: (_, _, _) => Text(
            ar ? 'تعذر تحميل الإيصال.' : 'Could not load the receipt.',
            style: const TextStyle(color: Colors.red),
          ),
        ),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 760,
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      ar ? 'إيصال التحويل #${widget.billingId}' : 'Transfer receipt #${widget.billingId}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (_bytes != null)
                    IconButton(
                      tooltip: ar ? 'تحميل' : 'Download',
                      onPressed: _download,
                      icon: const Icon(Icons.download),
                    ),
                  IconButton(
                    tooltip: ar ? 'إغلاق' : 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: Container(
                constraints: const BoxConstraints(minHeight: 300),
                color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                padding: const EdgeInsets.all(12),
                alignment: Alignment.center,
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
