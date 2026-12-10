import 'dart:async';
import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/config/app_config.dart';
import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/network/sse.dart';
import '../../core/storage/secure_session.dart';
import '../../core/utils/image_guards.dart';
import '../../core/utils/translate.dart';
import '../ai_models/ai_helpers.dart';

/// A file attached to the next message (web `attachedFile`).
class AiAttachment {
  const AiAttachment({required this.name, required this.mime, required this.dataUri});
  final String name;
  final String mime;

  /// `data:<mime>;base64,...` — sent as `image_url` for any file type, as the web does.
  final String dataUri;

  bool get isImage => mime.startsWith('image/');
}

/// One chat message (web NewAIView message object).
class AiMessage extends Equatable {
  const AiMessage({
    required this.role,
    this.content = '',
    this.thinking = '',
    this.isThinking = false,
    this.image,
    this.fileName,
    this.notAgri = false,
    this.premiumUsed = false,
    this.sponsored = const [],
    this.apiContent,
  });

  final String role;
  final String content;
  final String thinking;
  final bool isThinking;

  /// Image preview data URI (not persisted).
  final String? image;
  final String? fileName;
  final bool notAgri;
  final bool premiumUsed;
  final List<Map<String, dynamic>> sponsored;

  /// What was sent to the API for this turn (prefix / multimodal); not persisted.
  final Object? apiContent;

  bool get isUser => role == 'user';

  AiMessage copyWith({
    String? content,
    String? thinking,
    bool? isThinking,
    bool? notAgri,
    bool? premiumUsed,
    List<Map<String, dynamic>>? sponsored,
  }) => AiMessage(
    role: role,
    content: content ?? this.content,
    thinking: thinking ?? this.thinking,
    isThinking: isThinking ?? this.isThinking,
    image: image,
    fileName: fileName,
    notAgri: notAgri ?? this.notAgri,
    premiumUsed: premiumUsed ?? this.premiumUsed,
    sponsored: sponsored ?? this.sponsored,
    apiContent: apiContent,
  );

  /// Light copy for storage (web `saveSession`): no image, data URI or apiContent.
  Map<String, dynamic> toStorage() => {
    'role': role,
    'content': content,
    'thinking': thinking,
    'fileName': fileName,
    'notAgri': notAgri,
    'premiumUsed': premiumUsed,
    if (sponsored.isNotEmpty) 'sponsored': sponsored.take(3).toList(),
  };

  factory AiMessage.fromStorage(Map<String, dynamic> j) {
    final c = j['content'];
    String content = '';
    if (c is String) {
      content = c;
    } else if (c is List) {
      final text = c.whereType<Map>().where((p) => p['type'] == 'text');
      content = text.isEmpty ? '' : '${text.first['text'] ?? ''}';
    }
    return AiMessage(
      role: '${j['role'] ?? 'user'}',
      content: content,
      thinking: '${j['thinking'] ?? ''}',
      fileName: j['fileName'] as String?,
      notAgri: j['notAgri'] == true,
      premiumUsed: j['premiumUsed'] == true,
      sponsored: j['sponsored'] is List
          ? (j['sponsored'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : const [],
    );
  }

  @override
  List<Object?> get props =>
      [role, content, thinking, isThinking, image, fileName, notAgri, premiumUsed, sponsored, apiContent];
}

class ChatSession extends Equatable {
  const ChatSession({required this.id, required this.preview, required this.messages, required this.updatedAt});
  final String id;
  final String preview;
  final List<AiMessage> messages;
  final int updatedAt;

  Map<String, dynamic> toStorage() => {
    'id': id,
    'preview': preview,
    'messages': [for (final m in messages) m.toStorage()],
    'updatedAt': updatedAt,
  };

  factory ChatSession.fromStorage(Map<String, dynamic> j) => ChatSession(
    id: '${j['id']}',
    preview: '${j['preview'] ?? 'New chat'}',
    messages: j['messages'] is List
        ? (j['messages'] as List).whereType<Map>().map((m) => AiMessage.fromStorage(Map<String, dynamic>.from(m))).toList()
        : const [],
    updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
  );

  @override
  List<Object?> get props => [id, preview, messages, updatedAt];
}

class AdvancedAiState extends Equatable {
  const AdvancedAiState({
    required this.sessionId,
    this.messages = const [],
    this.sessions = const [],
    this.isTyping = false,
    this.online = true,
    this.answerNow = false,
    this.usePremium = false,
    this.premiumEnabled = false,
    this.premiumCost = 0,
  });

  final String sessionId;
  final List<AiMessage> messages;
  final List<ChatSession> sessions;
  final bool isTyping;
  final bool online;
  final bool answerNow;
  final bool usePremium;
  final bool premiumEnabled;
  final int premiumCost;

  AdvancedAiState copyWith({
    String? sessionId,
    List<AiMessage>? messages,
    List<ChatSession>? sessions,
    bool? isTyping,
    bool? online,
    bool? answerNow,
    bool? usePremium,
    bool? premiumEnabled,
    int? premiumCost,
  }) => AdvancedAiState(
    sessionId: sessionId ?? this.sessionId,
    messages: messages ?? this.messages,
    sessions: sessions ?? this.sessions,
    isTyping: isTyping ?? this.isTyping,
    online: online ?? this.online,
    answerNow: answerNow ?? this.answerNow,
    usePremium: usePremium ?? this.usePremium,
    premiumEnabled: premiumEnabled ?? this.premiumEnabled,
    premiumCost: premiumCost ?? this.premiumCost,
  );

  @override
  List<Object?> get props =>
      [sessionId, messages, sessions, isTyping, online, answerNow, usePremium, premiumEnabled, premiumCost];
}

/// Web `views/NewAIView.js`: streaming chat on `/v1/openrouter-chat` with
/// locally persisted sessions, answer-now / premium flags and a health check.
class AdvancedAiCubit extends Cubit<AdvancedAiState> {
  AdvancedAiCubit(this._api, {SecureSession? storage, bool autoStart = true})
    : _store = storage,
      super(AdvancedAiState(sessionId: _newId())) {
    if (autoStart) init();
  }

  final ApiClient _api;
  final SecureSession? _store;
  final SseRun _run = SseRun();
  Timer? _health;
  int _gen = 0;

  static const historyKey = 'geonutria_chat_history';
  static const answerNowKey = 'gn_ai_answer_now';
  static const premiumKey = 'gn_ai_premium';
  static const maxSessions = 30;

  static int _lastId = 0;

  /// Web `Date.now().toString()`, kept unique within the process.
  static String _newId() {
    var n = DateTime.now().millisecondsSinceEpoch;
    if (n <= _lastId) n = _lastId + 1;
    _lastId = n;
    return '$n';
  }

  Future<void> init() async {
    _health = Timer.periodic(const Duration(seconds: 30), (_) => checkHealth());
    unawaited(checkHealth());
    unawaited(_loadConfig());
    await _loadLocal();
  }

  Future<void> _loadConfig() async {
    final cfg = await AppConfig.load(_api);
    if (isClosed) return;
    emit(state.copyWith(premiumEnabled: cfg.premiumAiEnabled, premiumCost: cfg.premiumAiCost));
  }

  Future<void> checkHealth() async {
    bool ok;
    try {
      await _api.get('/v1/health');
      ok = true;
    } catch (_) {
      ok = false;
    }
    if (!isClosed) emit(state.copyWith(online: ok));
  }

  Future<String?> _read(String key) async {
    try {
      return await _store?.readValue(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(String key, String? value) async {
    try {
      await _store?.writeValue(key, value);
    } catch (_) {}
  }

  Future<void> _loadLocal() async {
    final answerNow = await _read(answerNowKey) == '1';
    final premium = await _read(premiumKey) == '1';
    final sessions = <ChatSession>[];
    final raw = await _read(historyKey);
    if (raw != null) {
      try {
        final list = jsonDecode(raw);
        if (list is List) {
          sessions.addAll(list.whereType<Map>().map((m) => ChatSession.fromStorage(Map<String, dynamic>.from(m))));
        }
      } catch (_) {}
    }
    if (isClosed) return;
    emit(state.copyWith(answerNow: answerNow, usePremium: premium, sessions: sessions));
  }

  void setAnswerNow(bool v) {
    emit(state.copyWith(answerNow: v));
    _write(answerNowKey, v ? '1' : '0');
  }

  void setUsePremium(bool v) {
    emit(state.copyWith(usePremium: v));
    _write(premiumKey, v ? '1' : '0');
  }

  /// Web `saveSession` + `setChatHistory(loadHistory())`.
  Future<void> _persist() async {
    if (state.messages.isEmpty) return;
    final firstUser = state.messages.where((m) => m.isUser);
    final text = firstUser.isEmpty ? '' : firstUser.first.content;
    final preview = text.isEmpty ? 'New chat' : (text.length > 60 ? text.substring(0, 60) : text);
    final session = ChatSession(
      id: state.sessionId,
      preview: preview,
      messages: [for (final m in state.messages) AiMessage.fromStorage(m.toStorage())],
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    final sessions = [...state.sessions];
    final idx = sessions.indexWhere((s) => s.id == session.id);
    if (idx >= 0) {
      sessions[idx] = session;
    } else {
      sessions.insert(0, session);
    }
    var kept = sessions.take(maxSessions).toList();
    emit(state.copyWith(sessions: kept));
    if (_store == null) return;
    while (true) {
      try {
        await _store.writeValue(historyKey, jsonEncode([for (final s in kept) s.toStorage()]));
        return;
      } catch (_) {
        // Too large: drop old sessions one by one, then clear as a last resort.
        if (kept.length <= 1) {
          await _write(historyKey, null);
          return;
        }
        kept = kept.sublist(0, kept.length - 1);
      }
    }
  }

  void stop() {
    _run.cancel();
    if (state.isTyping) emit(state.copyWith(isTyping: false));
  }

  /// "New chat": stop, clear, new session id.
  void newChat() {
    stop();
    emit(state.copyWith(messages: const [], sessionId: _newId()));
  }

  void loadSession(ChatSession session) {
    stop();
    emit(state.copyWith(sessionId: session.id, messages: session.messages));
  }

  /// Web `sendMessage(presetText, suggestionPrefix)`.
  Future<void> send(
    String text, {
    AiAttachment? attachment,
    String? prefix,
    required String lang,
    int? farmId,
    Map<String, dynamic> context = const {},
    String errorLabel = 'Error',
  }) async {
    if (text.trim().isEmpty && attachment == null) return;
    if (state.isTyping) stop();

    final apiText = prefix != null ? '$prefix\n\n$text' : text;
    final Object payload = attachment != null
        ? [
            {'type': 'text', 'text': apiText},
            {
              'type': 'image_url',
              'image_url': {'url': attachment.dataUri},
            },
          ]
        : apiText;
    final prior = state.messages;
    final userMsg = AiMessage(
      role: 'user',
      content: text,
      image: attachment != null && attachment.isImage ? attachment.dataUri : null,
      fileName: attachment?.name,
      apiContent: payload,
    );
    final apiMessages = [
      for (final m in prior) {'role': m.role, 'content': m.apiContent ?? m.content},
      {'role': 'user', 'content': payload},
    ];
    emit(state.copyWith(messages: [...prior, userMsg], isTyping: true));
    unawaited(_persist());

    final sessionId = state.sessionId;
    var assistantText = '';
    var started = false;

    void updateLast(AiMessage Function(AiMessage m) f) {
      if (isClosed || state.sessionId != sessionId) return;
      final msgs = [...state.messages];
      msgs[msgs.length - 1] = f(msgs.last);
      emit(state.copyWith(messages: msgs));
    }

    void start() {
      if (started) return;
      started = true;
      if (isClosed || state.sessionId != sessionId) return;
      emit(state.copyWith(messages: [...state.messages, const AiMessage(role: 'assistant')]));
    }

    final gen = ++_gen;
    try {
      final finished = await _run.run(
        _api.streamSse('/v1/openrouter-chat', body: {
          'messages': apiMessages,
          'stream': true,
          'lang': lang,
          'reasoning': {'effort': 'high'},
          'answer_now': state.answerNow,
          'premium': state.usePremium && state.premiumEnabled,
          'farm_id': farmId,
          'context': context,
        }),
        (ev) {
          start();
          if (ev.meta != null) {
            final meta = ev.meta!;
            updateLast((m) => m.copyWith(
              notAgri: meta['not_agri'] == true ? true : null,
              premiumUsed: meta['premium_used'] == true ? true : null,
              sponsored: meta['sponsored'] is List && (meta['sponsored'] as List).isNotEmpty
                  ? (meta['sponsored'] as List).whereType<Map>().take(3).map((e) => Map<String, dynamic>.from(e)).toList()
                  : null,
            ));
          } else if (ev.error != null) {
            updateLast((m) => m.copyWith(content: '**Error**: ${ev.error}'));
          } else if (ev.reasoning != null && ev.reasoning!.isNotEmpty) {
            updateLast((m) => m.copyWith(thinking: m.thinking + ev.reasoning!, isThinking: true));
          } else if (ev.content != null && ev.content!.isNotEmpty) {
            assistantText += ev.content!;
            updateLast((m) => m.copyWith(content: m.content + ev.content!, isThinking: false));
          }
        },
      );
      // Stopped by the user: whatever streamed is real, just truncated.
      if (finished) start();
    } catch (e) {
      final msg = e is InsufficientCreditsException
          ? (lang == 'ar' ? 'رصيدك غير كافٍ. اشحن رصيدك ثم حاول مرة أخرى.' : 'Not enough credits. Top up and try again.')
          : (e is AppException ? e.message : '$e');
      if (!isClosed && state.sessionId == sessionId) {
        emit(state.copyWith(messages: [
          ...state.messages,
          AiMessage(role: 'assistant', content: '**$errorLabel**: $msg'),
        ]));
      }
    }
    if (isClosed) return;
    if (state.sessionId == sessionId && gen == _gen) {
      final msgs = state.messages;
      if (msgs.isNotEmpty && !msgs.last.isUser && msgs.last.isThinking) {
        updateLast((m) => m.copyWith(isThinking: false));
      }
      emit(state.copyWith(isTyping: false));
      unawaited(_persist());
    }
    _captureTurn(prior, userMsg, assistantText, sessionId, context, lang);
  }

  /// Web `captureTurn` + `buildAdvancedAi`. Thinking never reaches the report.
  void _captureTurn(
    List<AiMessage> prior,
    AiMessage userMsg,
    String assistantText,
    String sessionId,
    Map<String, dynamic> context,
    String lang,
  ) {
    final answer = stripThink(assistantText);
    if (answer.trim().isEmpty) return;
    final transcript = [...prior, userMsg, AiMessage(role: 'assistant', content: answer)];
    final turns = <Map<String, String>>[];
    for (var i = 0; i < transcript.length; i++) {
      final m = transcript[i];
      if (!m.isUser || i + 1 >= transcript.length || transcript[i + 1].isUser) continue;
      final q = m.content;
      final a = transcript[i + 1].content;
      if (q.isEmpty && a.isEmpty) continue;
      turns.add({'question': q, 'answer': a});
    }
    final images = <Map<String, String>>[];
    for (final m in transcript) {
      final uri = m.isUser ? m.image : null;
      if (uri != null && uri.startsWith('data:image')) images.add({'name': m.fileName ?? 'attachment', 'uri': uri});
    }
    final attachments = <Map<String, dynamic>>[];
    for (final img in images.skip(images.length > 2 ? images.length - 2 : 0)) {
      String? capped;
      try {
        capped = capDataUrl(img['uri']);
      } catch (_) {}
      if (capped == null) continue;
      final mime = capped.substring(5).split(';').first;
      attachments.add({'name': img['name'], 'mime': mime.isEmpty ? 'image/jpeg' : mime, 'image_base64': capped});
    }
    _api.reports.record('advanced_ai', {
      'advanced_ai': {
        'session_id': 's_$sessionId',
        'session_date': DateTime.now().toUtc().toIso8601String(),
        'model': 'openrouter',
        'context': context,
        'turns': turns.skip(turns.length > 6 ? turns.length - 6 : 0).toList(),
        'attachments': attachments,
      },
    }, lang: lang);
  }

  /// Language switch: re-translate assistant answers (skipped while streaming).
  Future<void> retranslate(String lang) async {
    if (state.isTyping || state.messages.isEmpty) return;
    final sessionId = state.sessionId;
    final source = state.messages;
    var changed = false;
    final out = <AiMessage>[];
    for (final m in source) {
      if (!m.isUser && m.content.isNotEmpty) {
        final t = await TextTranslator.translate(m.content, lang);
        if (t != m.content) changed = true;
        out.add(m.copyWith(content: t));
      } else {
        out.add(m);
      }
    }
    if (isClosed || !changed || state.sessionId != sessionId || state.isTyping || state.messages != source) return;
    emit(state.copyWith(messages: out));
    unawaited(_persist());
  }

  @override
  Future<void> close() {
    _health?.cancel();
    _run.cancel();
    return super.close();
  }
}
