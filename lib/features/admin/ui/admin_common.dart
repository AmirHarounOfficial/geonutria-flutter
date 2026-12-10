import 'package:flutter/material.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/validation/validation_rules.dart';

/// `window.confirm(message)`.
Future<bool> adminConfirm(BuildContext context, String message) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(ctx.wt('admin.common.cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ctx.l('OK', 'موافق')),
        ),
      ],
    ),
  );
  return ok == true;
}

/// `window.alert(message)`.
Future<void> adminAlert(BuildContext context, String message) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.l('OK', 'موافق')),
        ),
      ],
    ),
  );
}

/// JS `parseInt(v) || 0` (leading integer, Arabic digits accepted).
int jsParseInt(String? v) {
  final m = RegExp(r'^\s*([+-]?\d+)').firstMatch(normalizeDigits(v ?? ''));
  return m == null ? 0 : (int.tryParse(m.group(1)!) ?? 0);
}

/// JS `parseInt(v)` that may be NaN (null here).
int? jsParseIntOrNull(String? v) {
  final m = RegExp(r'^\s*([+-]?\d+)').firstMatch(normalizeDigits(v ?? ''));
  return m == null ? null : int.tryParse(m.group(1)!);
}

/// JS `parseFloat(v)` (NaN → null).
double? jsParseFloat(String? v) {
  final m = RegExp(r'^\s*([+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?)')
      .firstMatch(normalizeDigits(v ?? ''));
  return m == null ? null : double.tryParse(m.group(1)!);
}

/// JS `Number(v) || 0` (empty → 0, invalid → 0). Whole numbers stay ints.
num jsNumber(Object? v) {
  if (v is num) return v;
  final s = normalizeDigits('${v ?? ''}').trim();
  if (s.isEmpty) return 0;
  final d = double.tryParse(s);
  if (d == null || d.isNaN) return 0;
  return d == d.truncateToDouble() ? d.toInt() : d;
}

/// The `{ type: 'ok'|'error', text }` notice of `AdminContentManagers.js`.
class AdminNotice {
  const AdminNotice.ok(this.text) : error = false;
  const AdminNotice.error(this.text) : error = true;
  final String text;
  final bool error;
}

class AdminNoticeView extends StatelessWidget {
  const AdminNoticeView({super.key, required this.notice});
  final AdminNotice? notice;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    if (n == null) return const SizedBox.shrink();
    final c = n.error ? Colors.red.shade700 : Colors.green.shade700;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(n.text, style: TextStyle(color: c, fontSize: 13)),
    );
  }
}

/// White/dark rounded panel used across the admin tabs.
class AdminCard extends StatelessWidget {
  const AdminCard({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: child,
    );
  }
}

/// Section heading in the web's olive colour.
class AdminHeading extends StatelessWidget {
  const AdminHeading(this.text, {super.key, this.size = 18});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.bold,
          color: context.palette.leaf,
        ),
      );
}

/// Refresh button with a spinning icon while [busy].
class AdminRefreshButton extends StatelessWidget {
  const AdminRefreshButton({
    super.key,
    required this.onPressed,
    this.busy = false,
    this.label,
  });
  final VoidCallback onPressed;
  final bool busy;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final icon = busy
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.refresh, size: 18);
    if (label == null) {
      return IconButton.outlined(
        onPressed: onPressed,
        icon: icon,
        tooltip: context.l('Refresh', 'تحديث'),
      );
    }
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon,
      label: Text(label!),
    );
  }
}

/// Small bold field label (`labelCls`).
class AdminLabel extends StatelessWidget {
  const AdminLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
}

/// Labelled text input (`<Field label><input/></Field>`).
class AdminField extends StatelessWidget {
  const AdminField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.textDirection,
    this.readOnly = false,
    this.onChanged,
    this.maxLength,
    this.monospace = false,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final TextDirection? textDirection;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  final int? maxLength;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdminLabel(label),
        TextField(
          controller: controller,
          maxLines: maxLines,
          minLines: 1,
          readOnly: readOnly,
          keyboardType: keyboardType,
          textDirection: textDirection,
          onChanged: onChanged,
          maxLength: maxLength,
          style: monospace ? const TextStyle(fontFamily: 'monospace') : null,
          decoration: InputDecoration(
            isDense: true,
            hintText: hint,
            counterText: '',
            filled: readOnly,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
      ],
    );
  }
}

/// `errText(e, ar)` from `AdminContentManagers.js`.
String adminErrText(BuildContext context, Object e) {
  final m = e.toString().trim();
  if (m.isNotEmpty) return m;
  return context.l('Something went wrong.', 'حدث خطأ، حاول مرة أخرى.');
}
