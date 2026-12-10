import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';

/// Web `ThinkingAccordion` (purple, monospace, max 192 px).
class ThinkingAccordion extends StatefulWidget {
  const ThinkingAccordion({super.key, required this.content, this.defaultOpen = false});

  final String content;
  final bool defaultOpen;

  @override
  State<ThinkingAccordion> createState() => _ThinkingAccordionState();
}

class _ThinkingAccordionState extends State<ThinkingAccordion> {
  late bool _open = widget.defaultOpen;

  @override
  Widget build(BuildContext context) {
    if (widget.content.isEmpty) return const SizedBox.shrink();
    const purple = Colors.purple;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: purple.withValues(alpha: 0.3)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Container(
            color: purple.withValues(alpha: 0.08),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              const Icon(Icons.psychology_outlined, size: 15, color: purple),
              const SizedBox(width: 6),
              Expanded(
                child: Text(context.l('🤔 AI Thinking', '🤔 تفكير الذكاء الاصطناعي'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: purple)),
              ),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(Icons.expand_more, size: 16, color: purple),
              ),
            ]),
          ),
        ),
        if (_open)
          Container(
            constraints: const BoxConstraints(maxHeight: 192),
            color: purple.withValues(alpha: 0.04),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(widget.content, style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: purple)),
            ),
          ),
      ]),
    );
  }
}

/// Web `AiMarkdown`: GFM markdown with headings in navy / copper / olive.
class AiMarkdown extends StatelessWidget {
  const AiMarkdown({super.key, required this.content});
  final String content;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final base = TextStyle(fontSize: 14, height: 1.55, color: scheme.onSurface.withValues(alpha: 0.85));
    return MarkdownBody(
      data: content,
      selectable: true,
      styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
        p: base,
        listBullet: base,
        h1: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: scheme.onSurface),
        h2: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: p.accent),
        h3: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: p.leaf),
        strong: TextStyle(fontWeight: FontWeight.bold, color: scheme.onSurface),
        tableHead: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: scheme.onSurface),
        tableBody: TextStyle(fontSize: 12, color: scheme.onSurface.withValues(alpha: 0.85)),
        tableHeadAlign: TextAlign.start,
        tableBorder: TableBorder.all(color: p.accent.withValues(alpha: 0.25)),
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        tableCellsDecoration: BoxDecoration(color: p.accent.withValues(alpha: 0.04)),
        code: TextStyle(fontSize: 12, fontFamily: 'monospace', color: p.accent, backgroundColor: scheme.surfaceContainerHighest),
        blockquoteDecoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: p.leaf, width: 4))),
      ),
    );
  }
}

/// Web `ChatBubble`: avatar, thinking accordion, markdown body and the
/// Translate / Regenerate / suggested-action buttons under AI replies.
class PesticideChatBubble extends StatefulWidget {
  const PesticideChatBubble({
    super.key,
    required this.isAI,
    required this.content,
    this.thinking = '',
    this.isStreaming = false,
    this.suggestedActions,
    this.onActionClick,
    this.onTranslate,
    this.onRegenerate,
    this.isLast = false,
  });

  final bool isAI;
  final String content;
  final String thinking;
  final bool isStreaming;
  final List<String>? suggestedActions;
  final ValueChanged<String>? onActionClick;
  final Future<void> Function()? onTranslate;
  final VoidCallback? onRegenerate;
  final bool isLast;

  @override
  State<PesticideChatBubble> createState() => _PesticideChatBubbleState();
}

class _PesticideChatBubbleState extends State<PesticideChatBubble> {
  bool _translating = false;

  Future<void> _translate() async {
    if (widget.onTranslate == null) return;
    setState(() => _translating = true);
    await widget.onTranslate!();
    if (mounted) setState(() => _translating = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final isAI = widget.isAI;

    Widget avatar(String emoji, {bool ai = true}) => Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: ai ? LinearGradient(colors: [p.accent, p.leaf]) : null,
            color: ai ? null : scheme.surfaceContainerHighest,
          ),
          child: Text(emoji, style: const TextStyle(fontSize: 15)),
        );

    final radius = BorderRadiusDirectional.only(
      topStart: Radius.circular(isAI ? 0 : 16),
      topEnd: Radius.circular(isAI ? 16 : 0),
      bottomStart: const Radius.circular(16),
      bottomEnd: const Radius.circular(16),
    );

    Widget body;
    if (isAI) {
      body = widget.isStreaming && widget.content.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: SizedBox(width: 36, child: LinearProgressIndicator(color: p.accent, minHeight: 3)),
            )
          : AiMarkdown(content: widget.content);
    } else {
      body = Text(widget.content, style: const TextStyle(color: Colors.white, height: 1.5));
    }

    Widget smallButton(IconData icon, String label, VoidCallback? onTap, {Widget? leading}) => TextButton.icon(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: scheme.onSurfaceVariant,
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
          icon: leading ?? Icon(icon, size: 14),
          label: Text(label),
        );

    final column = Column(
      crossAxisAlignment: isAI ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        if (isAI && widget.thinking.isNotEmpty)
          ThinkingAccordion(
            key: ValueKey('think-${widget.isStreaming}'),
            content: widget.thinking,
            defaultOpen: widget.isStreaming,
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isAI ? scheme.surface : p.accent,
            borderRadius: radius,
            border: isAI ? Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)) : null,
          ),
          child: body,
        ),
        if (isAI && !widget.isStreaming)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 6, start: 4),
            child: Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (widget.onTranslate != null)
                smallButton(
                  Icons.translate,
                  context.l('Translate', 'ترجمة'),
                  _translating ? null : _translate,
                  leading: _translating ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                ),
              if (widget.onRegenerate != null && widget.isLast)
                smallButton(Icons.refresh, context.l('Regenerate', 'إعادة التوليد'), widget.onRegenerate),
              for (final action in widget.suggestedActions ?? const <String>[])
                ActionChip(
                  onPressed: () => widget.onActionClick?.call(action),
                  label: Text('💡 $action', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: p.leafStrong)),
                  backgroundColor: p.leaf.withValues(alpha: 0.1),
                  side: BorderSide(color: p.leaf.withValues(alpha: 0.3)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
            ]),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, c) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: isAI ? MainAxisAlignment.start : MainAxisAlignment.end,
        children: [
          if (isAI) ...[avatar('🤖'), const SizedBox(width: 10)],
          ConstrainedBox(constraints: BoxConstraints(maxWidth: (c.maxWidth - 42) * 0.92), child: column),
          if (!isAI) ...[const SizedBox(width: 10), avatar('🧑‍🌾', ai: false)],
        ],
      ),
    );
  }
}
