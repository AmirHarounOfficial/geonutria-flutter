import 'package:flutter/material.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/error/app_exception.dart';
import 'profile_strings.dart';

/// `{type: 'ok'|'err', text}`.
class ProfileNotice {
  const ProfileNotice.ok(this.text) : ok = true;
  const ProfileNotice.err(this.text) : ok = false;
  final bool ok;
  final String text;
}

/// Web `Notice`.
class NoticeBox extends StatelessWidget {
  const NoticeBox(this.notice, {super.key});
  final ProfileNotice? notice;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    if (n == null) return const SizedBox.shrink();
    final color = n.ok ? const Color(0xFF047857) : const Color(0xFFE11D48);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(n.ok ? Icons.check_circle_outline : Icons.warning_amber_rounded, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              n.text,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Web `Card` with a titled header row.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: context.palette.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),
            const SizedBox(height: 12),
            if (subtitle != null) ...[
              Text(
                subtitle!,
                style: TextStyle(fontSize: 12, color: scheme.onSurface.withValues(alpha: 0.6)),
              ),
              const SizedBox(height: 12),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// Small label above a field (`block text-xs font-medium mb-1`).
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
  );
}

InputDecoration profileInput(BuildContext context, {String? hint, String? error}) =>
    InputDecoration(
      isDense: true,
      hintText: hint,
      hintMaxLines: 2,
      errorText: error,
      errorMaxLines: 3,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );

/// Text of a thrown error (`err.message || fallback`).
String errorMessage(Object e, String fallback) {
  if (e is AppException && e.message.isNotEmpty) return e.message;
  return fallback;
}

/// Web `alert(e.message || L.error)`.
Future<void> showAlert(BuildContext context, Object e) {
  final pt = context.pt;
  final text = errorMessage(e, pt.error);
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(pt.ok)),
      ],
    ),
  );
}

/// Avatar: picture or initials.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.url,
    required this.initials,
    this.size = 80,
    this.onError,
  });

  final String? url;
  final String initials;
  final double size;
  final VoidCallback? onError;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: context.palette.accent,
      child: Text(
        initials,
        style: TextStyle(color: Colors.white, fontSize: size * 0.3, fontWeight: FontWeight.bold),
      ),
    );
    return ClipOval(
      child: (url == null || url!.isEmpty)
          ? fallback
          : Image.network(
              url!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) {
                if (onError != null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) => onError!());
                }
                return fallback;
              },
            ),
    );
  }
}
