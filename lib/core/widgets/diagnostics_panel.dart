import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../config/app_themes.dart';
import '../localization/web_t.dart';

/// Port of web `components/DiagnosticsPanel.js`: the streamed AI result card
/// used by IoT, Crop, Soil and Yield (labels from `t.diagnostics`).
class DiagnosticsPanel extends StatefulWidget {
  const DiagnosticsPanel({
    super.key,
    required this.isStreaming,
    required this.streamContent,
    this.thinkingContent = '',
    this.isThinking = false,
    this.isComplete = false,
    this.hasError = false,
    this.errorMessage,
    this.onRetry,
    this.onNewAnalysis,
    this.title,
  });

  final bool isStreaming;
  final String streamContent;
  final String thinkingContent;
  final bool isThinking;
  final bool isComplete;
  final bool hasError;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onNewAnalysis;
  final String? title;

  static const _stressWords = [
    'stress', 'إجهاد', 'خطر', 'danger', 'warning', 'تحذير', 'مشكلة', 'problem',
    'disease', 'مرض', 'deficiency', 'نقص',
  ];

  @override
  State<DiagnosticsPanel> createState() => _DiagnosticsPanelState();
}

class _DiagnosticsPanelState extends State<DiagnosticsPanel> {
  bool _expanded = true;
  bool _thinkOpen = false;
  final _thinkScroll = ScrollController();

  @override
  void didUpdateWidget(covariant DiagnosticsPanel old) {
    super.didUpdateWidget(old);
    // Auto-expands while reasoning is live; auto-scrolls unless the user
    // scrolled up more than 15 px.
    if (widget.isThinking && !_thinkOpen) setState(() => _thinkOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_thinkScroll.hasClients) return;
      final pos = _thinkScroll.position;
      if (pos.maxScrollExtent - pos.pixels < 15 + 200) {
        _thinkScroll.jumpTo(pos.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _thinkScroll.dispose();
    super.dispose();
  }

  String get _status {
    if (widget.hasError) return 'error';
    if (widget.isComplete) {
      final lower = widget.streamContent.toLowerCase();
      return DiagnosticsPanel._stressWords.any(lower.contains) ? 'stress' : 'healthy';
    }
    return 'analyzing';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final status = _status;
    final (Color badge, String badgeText) = switch (status) {
      'error' => (const Color(0xFFE11D48), context.wt('diagnostics.errorTitle')),
      'stress' => (const Color(0xFFF59E0B), context.wt('diagnostics.statusStress')),
      'healthy' => (const Color(0xFF10B981), context.wt('diagnostics.statusHealthy')),
      _ => (p.accent, context.wt('diagnostics.statusAnalyzing')),
    };
    final sub = widget.isStreaming
        ? context.wt('diagnostics.liveStreaming')
        : widget.isComplete
            ? context.wt('diagnostics.analysisComplete')
            : context.wt('diagnostics.statusAnalyzing');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.psychology_alt_rounded, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title ?? context.wt('diagnostics.title'),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text(sub, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                if (widget.isComplete && widget.onNewAnalysis != null)
                  TextButton.icon(
                    onPressed: widget.onNewAnalysis,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: Text(context.wt('diagnostics.newAnalysis')),
                  ),
                IconButton(
                  tooltip: _expanded ? context.wt('diagnostics.collapse') : context.wt('diagnostics.expand'),
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badge.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(badgeText, style: TextStyle(color: badge, fontWeight: FontWeight.w700, fontSize: 12)),
              ),
            ),
            if (_expanded) ...[
              const SizedBox(height: 12),
              if (widget.hasError) ...[
                Text(widget.errorMessage?.isNotEmpty == true ? widget.errorMessage! : context.wt('diagnostics.errorDesc'),
                    style: const TextStyle(color: Color(0xFFE11D48))),
                if (widget.onRetry != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: widget.onRetry,
                    icon: const Icon(Icons.replay),
                    label: Text(context.wt('diagnostics.retryBtn')),
                  ),
                ],
              ] else ...[
                if (widget.thinkingContent.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          onTap: () => setState(() => _thinkOpen = !_thinkOpen),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                if (widget.isThinking)
                                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                else
                                  const Icon(Icons.lightbulb_outline, size: 16),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    widget.isThinking
                                        ? context.wt('diagnostics.thinkingLive')
                                        : context.wt('diagnostics.thinkingDone'),
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                ),
                                Icon(_thinkOpen ? Icons.expand_less : Icons.expand_more, size: 18),
                              ],
                            ),
                          ),
                        ),
                        if (_thinkOpen)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 240),
                            child: SingleChildScrollView(
                              controller: _thinkScroll,
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              child: Text(widget.thinkingContent,
                                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (widget.streamContent.isNotEmpty)
                  MarkdownBody(
                    data: widget.isStreaming ? '${widget.streamContent} ▍' : widget.streamContent,
                    selectable: !widget.isStreaming,
                  )
                else if (widget.isStreaming || widget.isThinking)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (widget.isComplete) ...[
                  const SizedBox(height: 12),
                  Text(context.wt('diagnostics.poweredBy'),
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}
