import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/config/app_themes.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../auth/bloc/auth_cubit.dart';

/// Opens the support panel (port of the web `components/SupportChatWidget.js`)
/// as a full-screen page, which is how the web shows it on phones.
///
/// * Users: "Smart help" bot (`POST /help/ask`) and "Talk to a person" (live
///   chat over `/support/ws/{uid}`, REST fallback `POST /support/message`).
///   [mode] `'bot'` opens the bot, any other non-null value the human chat
///   (web `open-support` event).
/// * Admins: the support inbox; [userId] opens that user's thread.
///
/// [screen] is the current tab id sent to the bot (web `activeTab`), and
/// [quickReplies] overrides the bot's quick prompts.
Future<void> openSupportChat(
  BuildContext context, {
  String? mode,
  int? userId,
  String? screen,
  List<String>? quickReplies,
}) async {
  final open = _SupportChatState._current;
  if (open != null && open.mounted) {
    open._applyOpenRequest(mode: mode, userId: userId, screen: screen);
    return;
  }
  final api = context.read<ApiClient>();
  int? uid = api.userId;
  var isAdmin = false;
  try {
    final s = context.read<AuthCubit>().state;
    uid = s.userId ?? uid;
    isAdmin = s.isAdmin || s.role?.toLowerCase() == 'admin';
  } catch (_) {}
  await Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => SupportChat(
      api: api,
      userId: uid,
      isAdmin: isAdmin,
      initialMode: mode,
      initialThreadUserId: userId,
      screen: screen ?? _lastScreen,
      quickReplies: quickReplies ?? const [],
    ),
  ));
}

String _lastScreen = 'dashboard';

/// The panel itself. Kept public so the shell may embed it.
class SupportChat extends StatefulWidget {
  const SupportChat({
    super.key,
    required this.api,
    required this.userId,
    required this.isAdmin,
    this.initialMode,
    this.initialThreadUserId,
    this.screen = 'dashboard',
    this.quickReplies = const [],
    this.embedded = false,
  });

  /// Hosted inside a screen: no status-bar padding and no close button.
  final bool embedded;
  final ApiClient api;
  final int? userId;
  final bool isAdmin;
  final String? initialMode;
  final int? initialThreadUserId;
  final String screen;
  final List<String> quickReplies;

  @override
  State<SupportChat> createState() => _SupportChatState();
}

// ── Strings (web TXT) ───────────────────────────────────────────────────
class _L {
  _L(this.ar);
  final bool ar;
  String s(String en, String a) => ar ? a : en;
  String get dock => s('Support & help', 'الدعم والمساعدة');
  String get bot => s('Smart help', 'المساعد الذكي');
  String get human => s('Talk to a person', 'تحدث مع موظف');
  String get inbox => s('Support inbox', 'صندوق الدعم');
  String get botHello => s("Hi! I'm the GeoNutria assistant. Ask me anything about the app and I'll walk you through it.",
      'أهلاً! أنا مساعد جيونيوتريا. اسألني عن أي حاجة في التطبيق وهشرحلك خطوة بخطوة.');
  String get humanHello => s(
      "Describe your problem and someone from the support team will reply here. You'll get a notification.",
      'اكتب مشكلتك وهيرد عليك أحد فريق الدعم هنا. هتوصلك إشعار لما يرد.');
  String get placeholder => s('Type a message...', 'اكتب رسالتك...');
  String get botError => s('The assistant is unavailable right now. Try again or talk to a person.',
      'المساعد مش متاح دلوقتي. جرّب تاني أو كلّم موظف.');
  String get handoff => s('Need more help? Talk to a person', 'محتاج مساعدة أكتر؟ كلّم موظف');
  String get from => s('From the guide', 'من دليل');
  String get you => s('You', 'أنت');
  String get agent => s('Support team', 'فريق الدعم');
  String get system => s('System', 'النظام');
  String get online => s('Online', 'متصل');
  String get offline => s('Offline', 'غير متصل');
  String get waiting => s('Awaiting reply', 'بانتظار رد');
  String get noThreads => s('No support conversations yet.', 'مفيش محادثات دعم حالياً.');
  String get resolve => s('Resolved', 'تم الحل');
  String get reopen => s('Reopen', 'إعادة فتح');
  String get back => s('Back', 'رجوع');
  String get sendFailed => s('Could not send, please try again.', 'تعذر الإرسال، حاول مرة أخرى.');
  String get close => s('Close', 'إغلاق');
  String status(String? st) => switch (st) {
        'Open' => s('Open', 'مفتوحة'),
        'In Progress' => s('In progress', 'جاري المتابعة'),
        'Resolved' => s('Resolved', 'تم الحل'),
        _ => st ?? '',
      };
}

const _quick = {
  'ar': {
    '_': ['إزاي أشحن رصيدي؟', 'إزاي أضيف جهاز جديد؟', 'إزاي أغيّر المظهر أو اللغة؟'],
    'control': ['إزاي أعمل جدول ري تلقائي؟', 'إزاي أعرف إمتى المضخة هتشتغل؟'],
    'satellite': ['إزاي أحدد أرضي على الخريطة؟', 'يعني إيه مؤشر NDVI؟'],
    'advanced_ai': ['إزاي أخلي المستشار يجاوب على طول؟', 'إيه هو النموذج المتقدم؟'],
    'billing': ['إزاي أدفع بإنستاباي؟', 'الرصيد بيتضاف إمتى بعد الدفع؟'],
  },
  'en': {
    '_': ['How do I top up my credits?', 'How do I add a new device?', 'How do I change the theme or language?'],
    'control': ['How do I create an automatic irrigation schedule?', 'How do I know when the pump will turn on?'],
    'satellite': ['How do I draw my farm on the map?', 'What does NDVI mean?'],
    'advanced_ai': ['How do I make the advisor answer right away?', 'What is the advanced model?'],
    'billing': ['How do I pay with InstaPay?', 'When are credits added after paying?'],
  },
};

/// Chat state that survives closing the panel (the web widget stays mounted).
class _Session {
  _Session(this.userId);
  final int? userId;
  String mode = 'bot';
  final List<Map<String, dynamic>> botMsgs = [];
  List<String> quickReplies = const [];
}

_Session? _session;

class _SupportChatState extends State<SupportChat> {
  static _SupportChatState? _current;

  late final _Session _s;
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  bool _botBusy = false;
  List<Map<String, dynamic>> _msgs = [];
  bool _connected = false;
  String _error = '';
  List<Map<String, dynamic>> _threads = [];
  Map<String, dynamic>? _activeThread;
  late String _screen = widget.screen;

  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _wsSub;
  Timer? _retry;
  bool _wsWanted = false;
  Timer? _threadsTimer;
  Timer? _threadTimer;

  ApiClient get _api => widget.api;
  bool get _admin => widget.isAdmin;
  String get _lang => context.isArabic ? 'ar' : 'en';

  @override
  void initState() {
    super.initState();
    if (!widget.embedded) _current = this;
    if (_session == null || _session!.userId != widget.userId) _session = _Session(widget.userId);
    _s = _session!;
    if (widget.quickReplies.isNotEmpty) _s.quickReplies = widget.quickReplies;
    _lastScreen = _screen;
    _input.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _applyOpenRequest(mode: widget.initialMode, userId: widget.initialThreadUserId, screen: null);
      if (_admin) _startThreadsPolling();
    });
  }

  @override
  void dispose() {
    if (_current == this) _current = null;
    _disconnect();
    _threadsTimer?.cancel();
    _threadTimer?.cancel();
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _applyOpenRequest({String? mode, int? userId, String? screen}) {
    if (!mounted) return;
    if (screen != null) {
      _screen = screen;
      _lastScreen = screen;
    }
    if (!_admin) {
      final target = mode == null ? _s.mode : (mode == 'bot' ? 'bot' : 'human');
      _setMode(target, force: target == 'human' && !_wsWanted);
    } else if (userId != null) {
      _openThread({'user_id': userId});
    }
  }

  // ── Scrolling ───────────────────────────────────────────────────────────
  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  // ── User: live chat ─────────────────────────────────────────────────────
  void _setMode(String mode, {bool force = false}) {
    if (_s.mode == mode && !force) return;
    setState(() {
      _s.mode = mode;
      _error = '';
    });
    if (mode == 'human') {
      _loadHistory();
      _connect();
    } else {
      _disconnect();
    }
    _toEnd();
  }

  Future<void> _loadHistory() async {
    try {
      final d = await _api.get('/support/history');
      if (!mounted) return;
      setState(() => _msgs = d is List ? d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : []);
      _toEnd();
    } catch (_) {}
  }

  void _connect() {
    if (_admin || widget.userId == null) return;
    _wsWanted = true;
    _retry?.cancel();
    _wsSub?.cancel();
    final url = _api.wsUrl('/support/ws/${widget.userId}?lang=${_lang == 'en' ? 'en' : 'ar'}');
    WebSocketChannel ch;
    try {
      ch = WebSocketChannel.connect(Uri.parse(url));
    } catch (_) {
      _scheduleReconnect();
      return;
    }
    _ws = ch;
    ch.ready.then((_) {
      if (mounted && _ws == ch) setState(() => _connected = true);
    }).catchError((Object _) {});
    _wsSub = ch.stream.listen(
      (frame) {
        try {
          final d = jsonDecode('$frame');
          if (d is Map && mounted) {
            setState(() => _msgs = [
                  ..._msgs,
                  {'role': d['role'], 'message': d['message'], 'timestamp': DateTime.now().toIso8601String()},
                ]);
            _toEnd();
          }
        } catch (_) {/* ignore malformed frames */}
      },
      onDone: () => _onClosed(ch),
      onError: (Object _) => _onClosed(ch),
      cancelOnError: true,
    );
  }

  void _onClosed(WebSocketChannel ch) {
    if (_ws != ch) return;
    _ws = null;
    if (mounted) setState(() => _connected = false);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_wsWanted || !mounted) return;
    _retry?.cancel();
    _retry = Timer(const Duration(milliseconds: 4000), () {
      if (mounted && _wsWanted && _s.mode == 'human') _connect();
    });
  }

  void _disconnect() {
    _wsWanted = false;
    _retry?.cancel();
    _wsSub?.cancel();
    _wsSub = null;
    _ws?.sink.close();
    _ws = null;
    if (mounted && _connected) setState(() => _connected = false);
  }

  Future<void> _sendHuman(String text) async {
    setState(() => _msgs = [
          ..._msgs,
          {'role': 'User', 'message': text, 'timestamp': DateTime.now().toIso8601String()},
        ]);
    _toEnd();
    final ws = _ws;
    if (ws != null && _connected) {
      ws.sink.add(jsonEncode({'message': text}));
      return;
    }
    try {
      final r = await _api.post('/support/message', body: {'message': text, 'lang': _lang});
      final ack = r is Map ? r['ack'] : null;
      if (ack != null && '$ack'.isNotEmpty && mounted) {
        setState(() => _msgs = [
              ..._msgs,
              {'role': 'System', 'message': '$ack', 'timestamp': DateTime.now().toIso8601String()},
            ]);
        _toEnd();
      }
    } catch (_) {
      if (mounted) setState(() => _error = _L(context.isArabic).sendFailed);
    }
  }

  // ── User: smart help bot ────────────────────────────────────────────────
  Future<void> _askBot(String text) async {
    final botError = _L(context.isArabic).botError;
    final last = _s.botMsgs.length > 6 ? _s.botMsgs.sublist(_s.botMsgs.length - 6) : List.of(_s.botMsgs);
    final history = [
      for (final m in last)
        if (m['error'] != true)
          {
            'role': m['role'],
            'content': '${m['content']}'.length > 1900 ? '${m['content']}'.substring(0, 1900) : '${m['content']}',
          },
    ];
    setState(() {
      _s.botMsgs.add({'role': 'user', 'content': text});
      _botBusy = true;
    });
    _toEnd();
    try {
      final r = await _api.post('/help/ask', body: {'question': text, 'screen': _screen, 'lang': _lang, 'history': history});
      final answer = r is Map ? '${r['answer'] ?? ''}' : '';
      final titles = r is Map && r['titles'] is List ? (r['titles'] as List).map((e) => '$e').toList() : <String>[];
      _s.botMsgs.add({'role': 'assistant', 'content': answer.isNotEmpty ? answer : botError, 'titles': titles});
    } catch (_) {
      _s.botMsgs.add({'role': 'assistant', 'content': botError, 'error': true});
    } finally {
      if (mounted) {
        setState(() => _botBusy = false);
        _toEnd();
      }
    }
  }

  void _handoff() {
    final lastQ = _s.botMsgs.reversed.where((m) => m['role'] == 'user').firstOrNull;
    _setMode('human');
    if (lastQ != null) _input.text = '${lastQ['content']}';
    Future.delayed(const Duration(milliseconds: 50), () {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  // ── Admin: inbox ────────────────────────────────────────────────────────
  void _startThreadsPolling() {
    if (!_admin || widget.userId == null) return;
    _loadThreads();
    _threadsTimer?.cancel();
    _threadsTimer = Timer.periodic(const Duration(milliseconds: 15000), (_) => _loadThreads());
  }

  Future<void> _loadThreads() async {
    if (!_admin) return;
    try {
      final d = await _api.get('/support/admin/threads');
      if (!mounted) return;
      setState(() => _threads = d is List ? d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : []);
    } catch (_) {}
  }

  void _openThread(Map<String, dynamic> th) {
    setState(() {
      _activeThread = th;
      _msgs = [];
      _error = '';
    });
    _threadTimer?.cancel();
    final uid = th['user_id'];
    Future<void> load() async {
      try {
        final d = await _api.get('/support/$uid/history');
        if (!mounted || _activeThread?['user_id'] != uid) return;
        final grew = d is List && d.length != _msgs.length;
        setState(() => _msgs = d is List ? d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : []);
        if (grew) _toEnd();
      } catch (_) {}
    }

    load();
    _threadTimer = Timer.periodic(const Duration(milliseconds: 5000), (_) => load());
  }

  void _closeThread() {
    _threadTimer?.cancel();
    setState(() {
      _activeThread = null;
      _msgs = [];
    });
  }

  Map<String, dynamic>? get _threadInfo {
    final a = _activeThread;
    if (a == null) return null;
    return _threads.where((t) => t['user_id'] == a['user_id']).firstOrNull ?? a;
  }

  Future<void> _replyAsAdmin(String text) async {
    setState(() => _msgs = [
          ..._msgs,
          {'role': 'Admin', 'message': text, 'timestamp': DateTime.now().toIso8601String()},
        ]);
    _toEnd();
    try {
      await _api.post('/support/admin/reply', body: {'user_id': _activeThread!['user_id'], 'message': text});
      _loadThreads();
    } catch (_) {
      if (mounted) setState(() => _error = _L(context.isArabic).sendFailed);
    }
  }

  Future<void> _setThreadStatus(String status) async {
    final info = _threadInfo;
    if (info == null || info['conversation_id'] == null) return;
    try {
      await _api.put('/support/admin/conversations/${info['conversation_id']}/status', body: {'status': status});
      _loadThreads();
    } catch (_) {
      if (mounted) setState(() => _error = _L(context.isArabic).sendFailed);
    }
  }

  // ── Composer ────────────────────────────────────────────────────────────
  void _submit([String? preset]) {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty) return;
    setState(() => _error = '');
    if (preset == null) _input.clear();
    if (_s.quickReplies.isNotEmpty) _s.quickReplies = const [];
    if (_admin) {
      if (_activeThread != null) _replyAsAdmin(text);
      return;
    }
    if (_s.mode == 'bot') {
      _askBot(text);
    } else {
      _sendHuman(text);
    }
  }

  String _timeOf(dynamic ts) {
    final d = DateTime.tryParse('${ts ?? ''}');
    if (d == null) return '';
    final s = DateFormat('hh:mm a', 'en').format(d.toLocal());
    return context.isArabic ? s.replaceAll('AM', 'ص').replaceAll('PM', 'م') : s;
  }

  // ── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final L = _L(context.isArabic);
    final p = context.palette;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final info = _threadInfo;
    final quickSource = _s.quickReplies.isNotEmpty
        ? _s.quickReplies
        : [...?_quick[_lang]![_screen], ..._quick[_lang]!['_']!];
    final quick = (!_admin && _s.mode == 'bot') ? quickSource.take(4).toList() : const <String>[];
    final showComposer = !_admin || _activeThread != null;

    final header = Container(
      color: p.ink,
      padding: EdgeInsets.fromLTRB(16, (widget.embedded ? 0 : MediaQuery.paddingOf(context).top) + 12, 8, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (_admin && _activeThread != null)
            IconButton(
              tooltip: L.back,
              onPressed: _closeThread,
              icon: Icon(isRtl ? Icons.arrow_forward : Icons.arrow_back, color: Colors.white),
            )
          else
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: Icon(
                _admin ? Icons.inbox_outlined : (_s.mode == 'bot' ? Icons.smart_toy_outlined : Icons.headset_mic_outlined),
                size: 16,
                color: p.accentSoft,
              ),
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                _admin
                    ? (info != null ? '${info['name'] ?? info['email'] ?? '#${info['user_id']}'}' : L.inbox)
                    : L.dock,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              if (!_admin && _s.mode == 'human')
                Row(children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _connected ? Colors.greenAccent.shade400 : Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(_connected ? L.online : L.offline,
                      style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.7))),
                ]),
              if (_admin && info != null)
                Text('${info['email'] ?? ''} · ${L.status(info['status']?.toString())}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.7))),
            ]),
          ),
          if (_admin && info != null && info['conversation_id'] != null)
            info['status'] == 'Resolved'
                ? TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: 0.1),
                    ),
                    onPressed: () => _setThreadStatus('Open'),
                    child: Text(L.reopen, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  )
                : TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.green.withValues(alpha: 0.8),
                    ),
                    onPressed: () => _setThreadStatus('Resolved'),
                    icon: const Icon(Icons.check_circle_outline, size: 14),
                    label: Text(L.resolve, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
          if (!widget.embedded)
          IconButton(
            tooltip: L.close,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close, color: Colors.white),
          ),
        ]),
        if (!_admin) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            margin: const EdgeInsetsDirectional.only(end: 8),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              for (final (id, icon, label) in [
                ('bot', Icons.smart_toy_outlined, L.bot),
                ('human', Icons.headset_mic_outlined, L.human),
              ])
                Expanded(
                  child: Material(
                    color: _s.mode == id ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _setMode(id),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        alignment: Alignment.center,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(icon, size: 14, color: _s.mode == id ? p.ink : Colors.white.withValues(alpha: 0.75)),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(label,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: _s.mode == id ? p.ink : Colors.white.withValues(alpha: 0.75),
                                )),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ],
      ]),
    );

    List<Widget> body;
    if (_admin && _activeThread == null) {
      body = _threads.isEmpty
          ? [
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Text(L.noThreads, textAlign: TextAlign.center),
              ),
            ]
          : [for (final th in _threads) _threadTile(th, L)];
    } else if (!_admin && _s.mode == 'bot') {
      body = [
        _Bubble(end: false, label: L.bot, child: Text(L.botHello)),
        for (final m in _s.botMsgs)
          m['role'] == 'user'
              ? _Bubble(end: true, mine: true, child: Text('${m['content']}'))
              : _Bubble(
                  end: false,
                  label: L.bot,
                  tone: m['error'] == true ? 'error' : null,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    MarkdownBody(data: '${m['content']}', selectable: true),
                    if (m['titles'] is List && (m['titles'] as List).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('${L.from}: ${(m['titles'] as List).join('، ')}',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Theme.of(context).hintColor)),
                      ),
                  ]),
                ),
        if (_botBusy)
          _Bubble(
            end: false,
            label: L.bot,
            child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
          ),
        if (_s.botMsgs.any((m) => m['role'] == 'assistant') && !_botBusy)
          Center(
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: p.accent),
              onPressed: _handoff,
              icon: const Icon(Icons.headset_mic_outlined, size: 14),
              label: Text(L.handoff, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
      ];
    } else {
      body = [
        if (!_admin) _Bubble(end: false, label: L.agent, child: Text(L.humanHello)),
        for (final m in _msgs) _humanBubble(m, L, info),
      ];
    }

    final composer = !showComposer
        ? const SizedBox.shrink()
        : Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border(top: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.2))),
            ),
            padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.paddingOf(context).bottom),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (quick.isNotEmpty && _s.botMsgs.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final q in quick)
                      ActionChip(
                        label: Text(q, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.leafStrong)),
                        backgroundColor: p.leaf.withValues(alpha: 0.1),
                        side: BorderSide(color: p.leaf.withValues(alpha: 0.3)),
                        onPressed: () => _submit(q),
                      ),
                  ]),
                ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(_error, style: TextStyle(fontSize: 11, color: Colors.red.shade600)),
                ),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    focusNode: _inputFocus,
                    maxLength: 1000,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      hintText: L.placeholder,
                      counterText: '',
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: L.placeholder,
                  style: IconButton.styleFrom(backgroundColor: p.accent, foregroundColor: Colors.white),
                  onPressed: (_input.text.trim().isEmpty || (_s.mode == 'bot' && !_admin && _botBusy)) ? null : _submit,
                  icon: Transform.flip(flipX: isRtl, child: const Icon(Icons.send, size: 18)),
                ),
              ]),
            ]),
          );

    return Scaffold(
      body: Column(children: [
        header,
        Expanded(
          child: ColoredBox(
            color: p.sand.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.04 : 0.4),
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.all(16),
              children: [
                for (final w in body) Padding(padding: const EdgeInsets.only(bottom: 12), child: w),
              ],
            ),
          ),
        ),
        composer,
      ]),
    );
  }

  Widget _humanBubble(Map<String, dynamic> m, _L L, Map<String, dynamic>? info) {
    final role = '${m['role'] ?? ''}';
    final mine = _admin ? (role == 'Admin' || role == 'Agent') : role == 'User';
    final label = role == 'User'
        ? (_admin ? '${info?['name'] ?? L.you}' : L.you)
        : (role == 'System' ? L.system : L.agent);
    return _Bubble(
      end: mine,
      mine: mine,
      label: mine ? null : label,
      time: _timeOf(m['timestamp']),
      tone: role == 'System' ? 'system' : null,
      child: Text('${m['message'] ?? ''}', style: TextStyle(color: mine ? Colors.white : null)),
    );
  }

  Widget _threadTile(Map<String, dynamic> th, _L L) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withValues(alpha: 0.6);
    final waiting = th['awaiting_reply'] == true && th['status'] != 'Resolved';
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openThread(th),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Stack(clipBehavior: Clip.none, children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: scheme.onSurface.withValues(alpha: 0.06),
                  child: Icon(Icons.person_outline, size: 15, color: muted),
                ),
                PositionedDirectional(
                  end: -1,
                  bottom: -1,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: th['online'] == true ? Colors.green : Colors.grey.shade400,
                      border: Border.all(color: scheme.surface, width: 2),
                    ),
                  ),
                ),
              ]),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${th['name'] ?? th['email'] ?? ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  Text('${th['preview'] ?? ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: muted)),
                ]),
              ),
              Text(_timeOf(th['last_message']), style: TextStyle(fontSize: 10, color: muted)),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              _tag(L.status(th['status']?.toString()), scheme.onSurface.withValues(alpha: 0.06), muted),
              if (waiting) ...[
                const SizedBox(width: 8),
                _tag(L.waiting, p.accent.withValues(alpha: 0.15), p.accent),
              ],
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _tag(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
        child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg)),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.end, required this.child, this.mine = false, this.label, this.time, this.tone});

  final bool end;
  final bool mine;
  final String? label;
  final String? time;
  final String? tone; // system | error
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    Color bg;
    Color? border;
    if (tone == 'system') {
      bg = p.leaf.withValues(alpha: 0.1);
      border = p.leaf.withValues(alpha: 0.2);
    } else if (tone == 'error') {
      bg = Colors.red.withValues(alpha: 0.08);
      border = Colors.red.withValues(alpha: 0.2);
    } else if (mine) {
      bg = p.accent;
    } else {
      bg = scheme.surface;
      border = scheme.outlineVariant;
    }
    const r = Radius.circular(16);
    const small = Radius.circular(4);
    return Align(
      alignment: end ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.85),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            border: border == null ? null : Border.all(color: border),
            borderRadius: BorderRadiusDirectional.only(
              topStart: r,
              topEnd: r,
              bottomStart: (!mine && tone == null) ? small : r,
              bottomEnd: mine ? small : r,
            ),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(fontSize: 14, height: 1.5, color: mine ? Colors.white : null),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (label != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(label!,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: mine ? Colors.white70 : p.accent)),
                ),
              child,
              if (time != null && time!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(time!,
                      style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : scheme.onSurface.withValues(alpha: 0.45))),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
