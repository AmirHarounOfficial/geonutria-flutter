import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/localization/app_lang.dart';
import '../../../core/network/sse.dart';
import '../../../core/utils/translate.dart';
import '../data/pesticide_models.dart';
import '../data/pesticide_repository.dart';

class PesticideState extends Equatable {
  const PesticideState({
    this.materials = PesticideMaterials.empty,
    this.materialsLoading = true,
    this.types = const [insecticideId],
    this.picked = const [],
    this.selectedGroups = const [],
    this.userCase = '',
    this.suggestLoading = false,
    this.suggestThinking = '',
    this.newlyAdded = const {},
    this.chat = const [],
    this.loading = false,
    this.streamingContent = '',
    this.streamingThinking = '',
  });

  final PesticideMaterials materials;
  final bool materialsLoading;

  /// `pesticide_types` (multi-select, Arabic ids).
  final List<String> types;

  /// `effective_materials`.
  final List<String> picked;
  final List<String> selectedGroups;
  final String userCase;
  final bool suggestLoading;
  final String suggestThinking;
  final Set<String> newlyAdded;
  final List<PesticideMessage> chat;
  final bool loading;
  final String streamingContent;
  final String streamingThinking;

  bool get hasChatStarted => chat.isNotEmpty || loading;
  bool get caseBlank => userCase.trim().isEmpty;

  /// Every ingredient of the selected types once, A–Z (all when none is
  /// selected), leaving out the ones already picked.
  List<String> get dropdownMaterials {
    final pool = types.isNotEmpty
        ? (types.expand((t) => materials.byType[t] ?? const <String>[]).toSet().toList()..sort(compareMaterials))
        : materials.all;
    final pickedKeys = picked.map((m) => materialKey(m, materials.aliases)).toSet();
    return pool.where((m) => !pickedKeys.contains(materialKey(m, materials.aliases))).toList();
  }

  PesticideState copyWith({
    PesticideMaterials? materials,
    bool? materialsLoading,
    List<String>? types,
    List<String>? picked,
    List<String>? selectedGroups,
    String? userCase,
    bool? suggestLoading,
    String? suggestThinking,
    Set<String>? newlyAdded,
    List<PesticideMessage>? chat,
    bool? loading,
    String? streamingContent,
    String? streamingThinking,
  }) =>
      PesticideState(
        materials: materials ?? this.materials,
        materialsLoading: materialsLoading ?? this.materialsLoading,
        types: types ?? this.types,
        picked: picked ?? this.picked,
        selectedGroups: selectedGroups ?? this.selectedGroups,
        userCase: userCase ?? this.userCase,
        suggestLoading: suggestLoading ?? this.suggestLoading,
        suggestThinking: suggestThinking ?? this.suggestThinking,
        newlyAdded: newlyAdded ?? this.newlyAdded,
        chat: chat ?? this.chat,
        loading: loading ?? this.loading,
        streamingContent: streamingContent ?? this.streamingContent,
        streamingThinking: streamingThinking ?? this.streamingThinking,
      );

  @override
  List<Object?> get props => [
        materials, materialsLoading, types, picked, selectedGroups, userCase, suggestLoading, suggestThinking,
        newlyAdded, chat, loading, streamingContent, streamingThinking,
      ];
}

/// Logic of the web `PesticideRecommenderView` (AgriBot).
class PesticideCubit extends Cubit<PesticideState> {
  PesticideCubit(this._repo, {required Map<String, dynamic> Function() readContext})
      : _readContext = readContext,
        super(const PesticideState());

  final PesticideRepository _repo;
  final Map<String, dynamic> Function() _readContext;
  StreamSubscription<SseEvent>? _chatSub;
  int _run = 0;
  Timer? _glowTimer;
  Timer? _thinkTimer;

  static String get _lang => AppLang.current == 'en' ? 'en' : 'ar';

  Future<void> loadMaterials() async {
    try {
      final m = await _repo.materials();
      if (!isClosed) emit(state.copyWith(materials: m));
    } catch (_) {
      // Web: console only.
    } finally {
      if (!isClosed) emit(state.copyWith(materialsLoading: false));
    }
  }

  // ── Form ─────────────────────────────────────────────────────────────────
  /// Multi-select; the last selected type cannot be deselected.
  void toggleType(String id) {
    final types = state.types;
    if (types.contains(id)) {
      if (types.length == 1) return;
      emit(state.copyWith(types: types.where((t) => t != id).toList()));
    } else {
      emit(state.copyWith(types: [...types, id]));
    }
  }

  void setUserCase(String v) => emit(state.copyWith(userCase: v));

  void toggleGroup(String id) => emit(state.copyWith(
        selectedGroups: state.selectedGroups.contains(id)
            ? state.selectedGroups.where((g) => g != id).toList()
            : [...state.selectedGroups, id],
      ));

  void addMaterial(String m) {
    if (m.isEmpty || state.picked.contains(m)) return;
    emit(state.copyWith(picked: [...state.picked, m]));
  }

  void removeMaterial(String m) => emit(state.copyWith(
        picked: state.picked.where((x) => x != m).toList(),
        newlyAdded: {...state.newlyAdded}..remove(m),
      ));

  /// "Reset": clears materials and types (to an empty list, as the web does).
  void resetSelection() => emit(state.copyWith(picked: const [], types: const [], newlyAdded: const {}, suggestThinking: ''));

  // ── AI Pick Type + Material ──────────────────────────────────────────────
  Future<void> aiSuggest() async {
    if (state.caseBlank) return;
    emit(state.copyWith(suggestLoading: true, suggestThinking: ''));
    try {
      final text = StringBuffer();
      final thinking = StringBuffer();
      await for (final ev in _repo.suggest({'user_case': state.userCase, 'context': _readContext(), 'lang': _lang})) {
        if (isClosed) return;
        if (ev.reasoning != null && ev.reasoning!.isNotEmpty) {
          thinking.write(ev.reasoning);
          emit(state.copyWith(suggestThinking: thinking.toString()));
        } else if (ev.content != null && ev.content!.isNotEmpty) {
          text.write(ev.content);
        }
      }
      _thinkTimer?.cancel();
      _thinkTimer = Timer(const Duration(milliseconds: 800), () {
        if (!isClosed) emit(state.copyWith(suggestThinking: ''));
      });

      final answer = text.toString();
      RegExpMatch? lastMatch(RegExp re) {
        final all = re.allMatches(answer).toList();
        return all.isEmpty ? null : all.last;
      }

      final typesMatch = lastMatch(RegExp(r'TYPES:\s*\[([^\]]+)\]', caseSensitive: false));
      if (typesMatch != null) {
        final valid = pesticideTypes.map((t) => t.id).toSet();
        final selected = <String>[];
        for (final raw in typesMatch.group(1)!.split(',')) {
          final t = typeKey(raw.replaceAll(RegExp(r'''['"]'''), ''));
          if (valid.contains(t) && !selected.contains(t)) selected.add(t);
        }
        if (selected.isNotEmpty) emit(state.copyWith(types: selected));
      }

      final matsMatch = lastMatch(RegExp(r'MATERIALS:\s*\[([^\]]+)\]', caseSensitive: false));
      if (matsMatch != null) {
        final suggested = parseSuggestedMaterials(matsMatch.group(1)!, state.materials.all, state.materials.aliases);
        if (suggested.isNotEmpty) {
          emit(state.copyWith(
            picked: {...state.picked, ...suggested}.toList(),
            newlyAdded: suggested.toSet(),
          ));
          _glowTimer?.cancel();
          _glowTimer = Timer(const Duration(milliseconds: 2500), () {
            if (!isClosed) emit(state.copyWith(newlyAdded: const {}));
          });
        }
      }
    } catch (_) {
      // Web: console only.
    }
    if (!isClosed) emit(state.copyWith(suggestLoading: false));
  }

  // ── Chat ─────────────────────────────────────────────────────────────────
  static String _errorText(Object e) {
    if (e is AppException) {
      return e.statusCode != null ? 'Server error (${e.statusCode})' : e.message;
    }
    return '$e';
  }

  /// Shared SSE runner (web `runChatStream`): aborts the previous run; an
  /// aborted run drops its partial answer.
  void _runChat(Stream<SseEvent> stream, {List<String>? suggestedActions}) {
    _chatSub?.cancel();
    final run = ++_run;
    emit(state.copyWith(loading: true, streamingContent: '', streamingThinking: ''));
    final content = StringBuffer();
    final thinking = StringBuffer();

    void finish(PesticideMessage? msg) {
      if (run != _run || isClosed) return;
      _chatSub = null;
      emit(state.copyWith(
        chat: msg == null ? state.chat : [...state.chat, msg],
        loading: false,
        streamingContent: '',
        streamingThinking: '',
      ));
    }

    _chatSub = stream.listen(
      (ev) {
        if (run != _run || isClosed) return;
        if (ev.error != null) {
          content.write('\n\n❌ ${ev.error}');
          emit(state.copyWith(streamingContent: content.toString()));
        } else if (ev.reasoning != null && ev.reasoning!.isNotEmpty) {
          thinking.write(ev.reasoning);
          emit(state.copyWith(streamingThinking: thinking.toString()));
        } else if (ev.content != null && ev.content!.isNotEmpty) {
          content.write(ev.content);
          emit(state.copyWith(streamingContent: content.toString()));
        }
      },
      onError: (Object e) {
        finish(PesticideMessage(role: 'assistant', content: '❌ ${_errorText(e)}'));
      },
      onDone: () {
        finish(PesticideMessage(
          role: 'assistant',
          content: content.toString(),
          thinking: thinking.toString(),
          suggestedActions: suggestedActions,
        ));
      },
      cancelOnError: true,
    );
  }

  void _streamConsultation(List<Map<String, dynamic>> history) {
    final formulations = <String>[
      for (final id in state.selectedGroups)
        ...formulationGroups.where((g) => g.id == id).expand((g) => g.values),
    ];
    final lang = _lang;
    _runChat(
      _repo.recommend({
        'pesticide_types': state.types,
        'pesticide_type': state.types.isNotEmpty ? state.types.first : null,
        'effective_materials': state.picked,
        'min_conc': 0,
        'max_conc': 100,
        'target_formulations': formulations,
        'user_case': state.userCase,
        'lang': lang,
        'context': _readContext(),
        'conversation_history': history,
      }),
      suggestedActions: [
        lang == 'ar'
            ? 'هل يمكنك اقتراح خطة عمل (برنامج مكافحة متكامل) باستخدام هذه المبيدات؟'
            : 'Can you suggest an action plan using these pesticides?',
      ],
    );
  }

  void _streamFollowUp(List<Map<String, dynamic>> history) =>
      _runChat(_repo.followup({'conversation_history': history, 'lang': _lang}));

  /// "Start Consultation".
  void firstAsk() {
    if (state.caseBlank) return;
    emit(state.copyWith(chat: [PesticideMessage(role: 'user', content: state.userCase)]));
    _streamConsultation(const []);
  }

  /// Follow-up turn (typed text or a suggested-action chip).
  void followUp(String text) {
    if (text.trim().isEmpty || state.loading) return;
    final history = [...state.chat, PesticideMessage(role: 'user', content: text)];
    emit(state.copyWith(chat: history));
    _streamFollowUp(history.map((m) => m.toApi()).toList());
  }

  /// "New Chat" / reset: aborts the stream and clears the conversation.
  void resetChat() {
    _chatSub?.cancel();
    _chatSub = null;
    _run++;
    emit(state.copyWith(chat: const [], streamingContent: '', streamingThinking: '', loading: false));
  }

  /// Re-asks the last question: the opening consultation or the last follow-up.
  void regenerateLast() {
    if (state.loading) return;
    final lastUser = state.chat.lastIndexWhere((m) => m.role == 'user');
    if (lastUser == -1) return;
    final kept = state.chat.sublist(0, lastUser + 1);
    emit(state.copyWith(chat: kept));
    if (lastUser == 0) {
      _streamConsultation(const []);
    } else {
      _streamFollowUp(kept.map((m) => m.toApi()).toList());
    }
  }

  /// Flips one reply between Arabic and English (whichever it is not in).
  Future<void> translateMessage(int index) async {
    if (index < 0 || index >= state.chat.length) return;
    final msg = state.chat[index];
    if (msg.content.isEmpty) return;
    final arabic = RegExp(r'[؀-ۿ]').allMatches(msg.content).length;
    final latin = RegExp(r'[A-Za-z]').allMatches(msg.content).length;
    final translated = await TextTranslator.translate(msg.content, arabic > latin ? 'en' : 'ar');
    if (isClosed) return;
    emit(state.copyWith(chat: [
      for (var i = 0; i < state.chat.length; i++)
        (i == index && identical(state.chat[i], msg)) ? msg.copyWith(content: translated) : state.chat[i],
    ]));
  }

  /// Language switch: translate the conversation already on screen; the
  /// result is dropped if the conversation changed meanwhile.
  Future<void> translateAll(String targetLang) async {
    if (state.chat.isEmpty || state.loading) return;
    final before = state.chat;
    final translated = await Future.wait(before.map((m) async {
      if (!m.isAssistant) return m;
      try {
        return m.copyWith(
          content: m.content.isNotEmpty ? await TextTranslator.translate(m.content, targetLang) : m.content,
          thinking: m.thinking.isNotEmpty ? await TextTranslator.translate(m.thinking, targetLang) : m.thinking,
        );
      } catch (_) {
        return m;
      }
    }));
    if (isClosed) return;
    if (state.chat.length == translated.length) emit(state.copyWith(chat: translated));
  }

  @override
  Future<void> close() {
    _chatSub?.cancel();
    _glowTimer?.cancel();
    _thinkTimer?.cancel();
    return super.close();
  }
}
