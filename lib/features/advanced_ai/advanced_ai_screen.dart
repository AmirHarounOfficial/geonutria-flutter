import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_themes.dart';
import '../../core/config/env.dart';
import '../../core/context/farm_context.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../../core/network/sse.dart';
import '../../core/storage/secure_session.dart';
import '../../core/utils/image_guards.dart';
import '../../core/widgets/data_uri_image.dart';
import '../ai_models/ai_helpers.dart';
import 'advanced_ai_cubit.dart';

/// Web `views/NewAIView.js` (the "advanced_ai" tab).
class AdvancedAiScreen extends StatelessWidget {
  const AdvancedAiScreen({super.key});

  @override
  Widget build(BuildContext context) {
    SecureSession? store;
    try {
      store = context.read<SecureSession>();
    } catch (_) {}
    return BlocProvider(
      create: (ctx) => AdvancedAiCubit(ctx.read<ApiClient>(), storage: store),
      child: const _AdvancedAiView(),
    );
  }
}

// Web ADVISOR_TXT (en, ar).
const _quickEn = [
  'Why are my tomato leaves turning yellow?',
  'Make a fertilization plan for mango',
  'When is the best time to irrigate in summer?',
];
const _quickAr = ['ليه أوراق الطماطم بتصفر؟', 'اعمل لي برنامج تسميد للمانجو', 'إمتى أنسب وقت للري في الصيف؟'];

class _AdvancedAiView extends StatefulWidget {
  const _AdvancedAiView();
  @override
  State<_AdvancedAiView> createState() => _AdvancedAiViewState();
}

class _AdvancedAiViewState extends State<_AdvancedAiView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  AiAttachment? _attached;
  bool _showHistory = false;
  bool _autoScroll = true;
  String? _lang;
  int? _copiedIdx;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      _autoScroll = p.maxScrollExtent - p.pixels < 100;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = context.isArabic ? 'ar' : 'en';
    if (_lang != null && _lang != lang) context.read<AdvancedAiCubit>().retranslate(lang);
    _lang = lang;
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _langCode => context.isArabic ? 'ar' : 'en';

  Future<void> _attach() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(context.l('Camera', 'الكاميرا')),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(context.l('Gallery', 'المعرض')),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: Text(context.l('File', 'ملف')),
              onTap: () => Navigator.pop(ctx, 'file'),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    AiAttachment? att;
    if (source == 'file') {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'pdf', 'doc', 'docx', 'txt', 'csv',
          'mp4', 'mov', 'webm', 'mp3', 'm4a', 'wav', 'ogg',
        ],
        withData: true,
      );
      final f = res?.files.isNotEmpty == true ? res!.files.first : null;
      final bytes = f?.bytes;
      if (f == null || bytes == null) return;
      final mime = _mimeFor(f.name, bytes);
      att = AiAttachment(name: f.name, mime: mime, dataUri: 'data:$mime;base64,${base64Encode(bytes)}');
    } else {
      final x = await ImagePicker().pickImage(
        source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      final mime = sniffImageMime(bytes);
      att = AiAttachment(name: x.name, mime: mime, dataUri: 'data:$mime;base64,${base64Encode(bytes)}');
    }
    if (mounted) setState(() => _attached = att);
  }

  static String _mimeFor(String name, List<int> bytes) {
    final ext = name.split('.').last.toLowerCase();
    const map = {
      'pdf': 'application/pdf',
      'doc': 'application/msword',
      'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'txt': 'text/plain',
      'csv': 'text/csv',
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'webm': 'video/webm',
      'mp3': 'audio/mpeg',
      'm4a': 'audio/mp4',
      'wav': 'audio/wav',
      'ogg': 'audio/ogg',
      'heic': 'image/heic',
    };
    return map[ext] ?? sniffImageMime(Uint8List.fromList(bytes), fallback: 'application/octet-stream');
  }

  /// Web `sendMessage(presetText, suggestionPrefix)`.
  void _send([String? preset, String? prefix]) {
    final text = preset ?? _input.text;
    if (text.trim().isEmpty && _attached == null) return;
    final farm = maybeFarmContext(context);
    final fs = farm?.state;
    context.read<AdvancedAiCubit>().send(
      text,
      attachment: _attached,
      prefix: prefix,
      lang: _langCode,
      farmId: fs?.activeFarmId,
      context: {
        'location': fs?.v('location') ?? '',
        'season': fs?.v('season') ?? '',
        'cropType': fs?.v('cropType') ?? '',
      },
      errorLabel: wtOr(context, 'new_ai.error', 'Error'),
    );
    _input.clear();
    setState(() {
      _attached = null;
      _autoScroll = true;
    });
  }

  Future<void> _copy(int idx, String text) async {
    await Clipboard.setData(ClipboardData(text: stripThink(text)));
    if (!mounted) return;
    setState(() => _copiedIdx = idx);
    Timer(const Duration(milliseconds: 1500), () {
      if (mounted && _copiedIdx == idx) setState(() => _copiedIdx = null);
    });
  }

  void _scrollToEnd() {
    if (!_autoScroll) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AdvancedAiCubit, AdvancedAiState>(
      listenWhen: (a, b) => a.messages != b.messages || a.isTyping != b.isTyping,
      listener: (_, _) => _scrollToEnd(),
      builder: (context, state) {
        final cubit = context.read<AdvancedAiCubit>();
        return Stack(
          children: [
            Column(
              children: [
                _header(context, state, cubit),
                Expanded(child: _messages(context, state)),
                _inputArea(context, state, cubit),
              ],
            ),
            if (_showHistory) ...[
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _showHistory = false),
                  child: Container(color: Colors.black26),
                ),
              ),
              PositionedDirectional(
                top: 0,
                bottom: 0,
                start: 0,
                width: 288,
                child: _historyPanel(context, state, cubit),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _historyPanel(BuildContext context, AdvancedAiState state, AdvancedAiCubit cubit) {
    final scheme = Theme.of(context).colorScheme;
    final p = context.palette;
    return Material(
      elevation: 12,
      color: scheme.surface,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(context.wt('new_ai.chatHistory'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _showHistory = false),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: state.sessions.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text(context.wt('new_ai.noHistory'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: state.sessions.length,
                      itemBuilder: (_, i) {
                        final s = state.sessions[i];
                        final current = s.id == state.sessionId;
                        return ListTile(
                          dense: true,
                          selected: current,
                          selectedColor: p.accent,
                          selectedTileColor: p.accent.withValues(alpha: 0.1),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          leading: const Icon(Icons.chat_bubble_outline, size: 16),
                          title: Text(s.preview, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: current ? FontWeight.w600 : FontWeight.normal)),
                          onTap: () {
                            cubit.loadSession(s);
                            setState(() => _showHistory = false);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, AdvancedAiState state, AdvancedAiCubit cubit) {
    final scheme = Theme.of(context).colorScheme;
    final p = context.palette;
    final farm = maybeFarmContext(context);
    final online = state.online;
    final onlineColor = online ? const Color(0xFF10B981) : const Color(0xFFF43F5E);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton.filledTonal(
                tooltip: context.wt('new_ai.chatHistory'),
                onPressed: () => setState(() => _showHistory = !_showHistory),
                icon: const Icon(Icons.history, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.wt('new_ai.title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    Text(context.wt('new_ai.subtitle'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: p.leaf, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: onlineColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 6, height: 6, decoration: BoxDecoration(color: onlineColor, shape: BoxShape.circle)),
                    const SizedBox(width: 5),
                    Text(online ? context.wt('new_ai.online') : context.wt('new_ai.offline'),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: onlineColor)),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                tooltip: context.wt('new_ai.newChat'),
                onPressed: () {
                  cubit.newChat();
                  _input.clear();
                  setState(() => _attached = null);
                },
                icon: const Icon(Icons.add_circle_outline, size: 18),
              ),
            ],
          ),
          if (farm != null)
            BlocBuilder<FarmContextCubit, FarmContextState>(
              bloc: farm,
              builder: (context, fs) {
                if (!fs.loaded) return const SizedBox.shrink();
                final on = fs.summary.isNotEmpty;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Tooltip(
                      message: on ? fs.summary : context.l('Add your farm details in your profile for sharper advice', 'أضف بيانات مزرعتك من الملف الشخصي لنصائح أدق'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: on ? p.leaf.withValues(alpha: 0.1) : null,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: on ? p.leaf.withValues(alpha: 0.25) : scheme.outlineVariant),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.spa_outlined, size: 12, color: on ? p.leaf : scheme.onSurfaceVariant),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                on
                                    ? context.l('Using your farm data', 'يستخدم بيانات مزرعتك')
                                    : context.l('Add your farm details in your profile for sharper advice', 'أضف بيانات مزرعتك من الملف الشخصي لنصائح أدق'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: on ? p.leaf : scheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _messages(BuildContext context, AdvancedAiState state) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    if (state.messages.isEmpty) {
      final quick = context.isArabic ? _quickAr : _quickEn;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 24),
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [p.accent.withValues(alpha: 0.15), p.leaf.withValues(alpha: 0.15)]),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(Icons.eco, size: 36, color: p.accent),
            ),
            const SizedBox(height: 20),
            Text(context.wt('new_ai.welcomeTitle'),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(context.wt('new_ai.welcomeDesc'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant, height: 1.5)),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in quick)
                  OutlinedButton(
                    onPressed: () => _send(q),
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    child: Text(q, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    final last = state.messages.last;
    final showDots = state.isTyping && last.content.isEmpty && last.thinking.isEmpty;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
      itemCount: state.messages.length + (showDots ? 1 : 0),
      itemBuilder: (ctx, i) {
        if (i >= state.messages.length) return const _TypingDots();
        final m = state.messages[i];
        final streamingThis = state.isTyping && i == state.messages.length - 1;
        return _Bubble(
          msg: m,
          canCopy: !m.isUser && m.content.isNotEmpty && !streamingThis,
          copied: _copiedIdx == i,
          onCopy: () => _copy(i, m.content),
        );
      },
    );
  }

  Widget _inputArea(BuildContext context, AdvancedAiState state, AdvancedAiCubit cubit) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final canSend = _input.text.trim().isNotEmpty || _attached != null;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3))),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.messages.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.check_circle_outline, size: 16),
                      label: Text(context.wt('new_ai.exportCompliance')),
                      onPressed: () => _send(context.wt('new_ai.exportComplianceDesc'),
                          '[SYSTEM INSTRUCTION: Focus response on European Export Compliance standards]'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.auto_awesome, size: 16),
                      label: Text(context.wt('new_ai.deepDiagnosis')),
                      onPressed: () => _send(
                          context.wt('new_ai.deepDiagnosisDesc'), '[SYSTEM INSTRUCTION: Perform a deep-dive diagnosis]'),
                    ),
                  ],
                ),
              ),
            if (_attached != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    border: Border.all(color: scheme.outlineVariant),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: _attached!.isImage
                            ? DataUriImage(dataUri: _attached!.dataUri, fit: BoxFit.cover)
                            : Container(
                                decoration: BoxDecoration(
                                  color: p.accent.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(Icons.attach_file, color: p.accent),
                              ),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(_attached!.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 14, color: Color(0xFFF43F5E)),
                        onPressed: () => setState(() => _attached = null),
                      ),
                    ],
                  ),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: context.l('Attach a photo or file', 'إرفاق صورة أو ملف'),
                  onPressed: _attach,
                  icon: const Icon(Icons.attach_file),
                ),
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: context.wt('new_ai.placeholder'),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (state.isTyping)
                  IconButton.filled(
                    tooltip: context.wt('new_ai.stop'),
                    style: IconButton.styleFrom(backgroundColor: const Color(0xFFF43F5E)),
                    onPressed: cubit.stop,
                    icon: const Icon(Icons.stop_circle_outlined, color: Colors.white),
                  )
                else
                  IconButton.filled(
                    tooltip: context.wt('new_ai.send'),
                    style: IconButton.styleFrom(backgroundColor: p.accent),
                    onPressed: canSend ? () => _send() : null,
                    icon: Icon(Icons.send, color: Colors.white, textDirection: Directionality.of(context)),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Tooltip(
                  message: context.l('The advisor will not ask follow-up questions and answers with the information available.',
                      'المستشار مش هيسأل أسئلة إضافية، وهيجاوب بالمعلومات المتاحة.'),
                  child: InkWell(
                    onTap: () => cubit.setAnswerNow(!state.answerNow),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: state.answerNow,
                          activeColor: p.accent,
                          onChanged: (v) => cubit.setAnswerNow(v ?? false),
                          visualDensity: VisualDensity.compact,
                        ),
                        Text(context.l('Answer now with what I gave', 'جاوب على طول باللي كتبته'),
                            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
                if (state.premiumEnabled)
                  Tooltip(
                    message: context
                        .l('Smarter and more precise, {cost} credits per message', 'أذكى وأدق، يخصم {cost} رصيد للرسالة')
                        .replaceAll('{cost}', '${state.premiumCost}'),
                    child: FilterChip(
                      selected: state.usePremium,
                      onSelected: cubit.setUsePremium,
                      showCheckmark: false,
                      selectedColor: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                      avatar: Icon(state.usePremium ? Icons.bolt : Icons.bolt_outlined, size: 14,
                          color: state.usePremium ? const Color(0xFFB45309) : null),
                      label: Text('${context.l('Advanced model', 'النموذج المتقدم')} · ${state.premiumCost}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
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

class _TypingDots extends StatelessWidget {
  const _TypingDots();
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: SizedBox(
          width: 40,
          height: 8,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 3; i++)
                Container(width: 8, height: 8, decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.msg, required this.canCopy, required this.copied, required this.onCopy});
  final AiMessage msg;
  final bool canCopy;
  final bool copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final p = context.palette;
    final isUser = msg.isUser;
    const amber = Color(0xFFF59E0B);
    final bg = isUser
        ? p.leaf.withValues(alpha: 0.1)
        : msg.notAgri
            ? amber.withValues(alpha: 0.1)
            : scheme.surfaceContainerLow;
    final border = isUser
        ? p.leaf.withValues(alpha: 0.15)
        : msg.notAgri
            ? amber.withValues(alpha: 0.3)
            : scheme.outlineVariant.withValues(alpha: 0.4);
    return Align(
      alignment: isUser ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.92),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isUser && (msg.notAgri || msg.premiumUsed))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      if (msg.notAgri)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.info_outline, size: 12, color: Color(0xFFB45309)),
                          const SizedBox(width: 4),
                          Text(context.l('Outside agriculture', 'خارج نطاق الزراعة'),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFB45309))),
                        ]),
                      if (msg.premiumUsed)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: amber.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.bolt, size: 11, color: Color(0xFFB45309)),
                            const SizedBox(width: 2),
                            Text(context.l('Advanced', 'متقدم'),
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFB45309))),
                          ]),
                        ),
                    ],
                  ),
                ),
              if (msg.image != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: DataUriImage(dataUri: msg.image!),
                  ),
                ),
              if (msg.fileName != null && msg.image == null)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.attach_file, size: 12),
                    const SizedBox(width: 6),
                    Flexible(child: Text(msg.fileName!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500))),
                  ]),
                ),
              if (!isUser && (msg.thinking.isNotEmpty || msg.isThinking))
                _ThinkingAccordion(thinking: msg.thinking, isLive: msg.isThinking),
              if (isUser)
                SelectableText(msg.content)
              else
                MarkdownBody(data: msg.content, selectable: true),
              if (!isUser && msg.sponsored.isNotEmpty) _SponsoredProducts(products: msg.sponsored),
              if (canCopy)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: copied ? context.l('Copied', 'تم النسخ') : context.l('Copy', 'نسخ'),
                    onPressed: onCopy,
                    icon: Icon(copied ? Icons.check : Icons.copy, size: 14),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SponsoredProducts extends StatelessWidget {
  const _SponsoredProducts({required this.products});
  final List<Map<String, dynamic>> products;

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    String pick(Map<String, dynamic> m, String key) {
      final a = '${m['${key}_ar'] ?? ''}';
      final e = '${m['${key}_en'] ?? ''}';
      return ar ? (a.isNotEmpty ? a : e) : (e.isNotEmpty ? e : a);
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.sell_outlined, size: 12, color: scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(context.l('Suggested products', 'منتجات مقترحة'),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
              child: Text(context.l('Sponsored', 'إعلان'), style: TextStyle(fontSize: 10, color: p.accent)),
            ),
          ]),
          const SizedBox(height: 8),
          for (final prod in products)
            Builder(builder: (context) {
              final name = pick(prod, 'name');
              final desc = pick(prod, 'description');
              final linkRaw = '${prod['link_url'] ?? ''}';
              final link = RegExp(r'^https?://', caseSensitive: false).hasMatch(linkRaw) ? linkRaw : null;
              final img = '${prod['image_url'] ?? ''}';
              final brand = '${prod['brand'] ?? ''}';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 56,
                        height: 56,
                        child: img.isNotEmpty
                            ? Image.network(Env.resolveMedia(img), fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Icon(Icons.spa, color: p.leaf))
                            : Container(color: p.leaf.withValues(alpha: 0.1), child: Icon(Icons.spa, color: p.leaf)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                          if (brand.isNotEmpty)
                            Text(brand, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                          if (desc.isNotEmpty)
                            Text(desc, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                          if (link != null)
                            InkWell(
                              onTap: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
                              child: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text(context.l('Details', 'التفاصيل'),
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.accent)),
                                  const SizedBox(width: 4),
                                  Icon(Icons.open_in_new, size: 11, color: p.accent),
                                ]),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

/// Web `ThinkingAccordion`: auto-expands while live, scrolls to the end.
class _ThinkingAccordion extends StatefulWidget {
  const _ThinkingAccordion({required this.thinking, required this.isLive});
  final String thinking;
  final bool isLive;

  @override
  State<_ThinkingAccordion> createState() => _ThinkingAccordionState();
}

class _ThinkingAccordionState extends State<_ThinkingAccordion> {
  late bool _expanded = widget.isLive;
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant _ThinkingAccordion old) {
    super.didUpdateWidget(old);
    if (widget.isLive && !old.isLive) _expanded = true;
    if (widget.isLive && _expanded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        final pos = _scroll.position;
        if (pos.maxScrollExtent - pos.pixels < 15 + 60) _scroll.jumpTo(pos.maxScrollExtent);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: _expanded ? 0.25 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.chevron_right, size: 14, color: p.accent),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.auto_awesome, size: 12, color: p.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.isLive ? wtOr(context, 'new_ai.thinkingLive', 'Reasoning…') : wtOr(context, 'new_ai.thinking', 'Thinking Process'),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: p.accent),
                    ),
                  ),
                  if (widget.isLive)
                    Container(width: 6, height: 6, decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle)),
                ],
              ),
            ),
          ),
          if (_expanded)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsetsDirectional.only(start: 16),
                decoration: BoxDecoration(
                  border: BorderDirectional(start: BorderSide(color: p.accent.withValues(alpha: 0.2), width: 2)),
                ),
                child: SingleChildScrollView(
                  controller: _scroll,
                  child: Text(widget.thinking,
                      style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: scheme.onSurfaceVariant, height: 1.5)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
