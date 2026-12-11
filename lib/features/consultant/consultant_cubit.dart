import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/api_client.dart';
import '../../core/network/app_events.dart';
import '../../core/utils/translate.dart';
import 'data/consultant_models.dart';
import 'data/consultant_repository.dart';

/// The option groups and their `selected_*` request field.
enum ConsultGroup { devices, soilScans, leafScans, cropRecs, yieldPreds, satellites, aerialPalms }

class ConsultantState extends Equatable {
  const ConsultantState({
    this.options = const ConsultantOptions(),
    this.history = const [],
    this.loading = false,
    this.customLoadingText = '',
    this.includeUserInfo = false,
    this.includeMacroWeather = false,
    this.selected = const {},
    this.toast,
    this.toastSeq = 0,
  });

  final ConsultantOptions options;
  final List<ChatMessage> history;
  final bool loading;
  final String customLoadingText;
  final bool includeUserInfo;
  final bool includeMacroWeather;
  final Map<ConsultGroup, int> selected;
  final String? toast;
  final int toastSeq;

  ConsultantState copyWith({
    ConsultantOptions? options,
    List<ChatMessage>? history,
    bool? loading,
    String? customLoadingText,
    bool? includeUserInfo,
    bool? includeMacroWeather,
    Map<ConsultGroup, int>? selected,
  }) => ConsultantState(
    options: options ?? this.options,
    history: history ?? this.history,
    loading: loading ?? this.loading,
    customLoadingText: customLoadingText ?? this.customLoadingText,
    includeUserInfo: includeUserInfo ?? this.includeUserInfo,
    includeMacroWeather: includeMacroWeather ?? this.includeMacroWeather,
    selected: selected ?? this.selected,
    toast: toast,
    toastSeq: toastSeq,
  );

  ConsultantState withToast(String msg) => ConsultantState(
    options: options,
    history: history,
    loading: loading,
    customLoadingText: customLoadingText,
    includeUserInfo: includeUserInfo,
    includeMacroWeather: includeMacroWeather,
    selected: selected,
    toast: msg,
    toastSeq: toastSeq + 1,
  );

  @override
  List<Object?> get props =>
      [options, history, loading, customLoadingText, includeUserInfo, includeMacroWeather, selected, toast, toastSeq];
}

/// Web `views/AIConsultantView.js`: options, start + poll (3 s × 60),
/// retry/toast rules, language re-translation and the report text.
class ConsultantCubit extends Cubit<ConsultantState> {
  ConsultantCubit(this._api, {ConsultantRepository? repo, this.pollInterval = const Duration(seconds: 3)})
    : _repo = repo ?? ConsultantRepository(_api),
      super(const ConsultantState());

  final ApiClient _api;
  final ConsultantRepository _repo;
  final Duration pollInterval;
  String? _historyLang;

  static const timeoutSentinel = 'AI_ERROR_TIMEOUT';
  static const connectionError = 'AI Connection Error. Please try again.';
  static const highTraffic = 'The server is currently experiencing high traffic. Please try again later.';

  Future<void> loadOptions() async {
    try {
      final options = await _repo.getOptions();
      if (!isClosed) emit(state.copyWith(options: options));
    } catch (_) {
      // Errors are swallowed, as on the web.
    }
  }

  void setIncludeUserInfo(bool v) => emit(state.copyWith(includeUserInfo: v));
  void setIncludeMacroWeather(bool v) => emit(state.copyWith(includeMacroWeather: v));

  void select(ConsultGroup group, int? id) {
    final next = Map<ConsultGroup, int>.from(state.selected);
    if (id == null) {
      next.remove(group);
    } else {
      next[group] = id;
    }
    emit(state.copyWith(selected: next));
  }

  ConsultantSelection get _selection {
    Set<int> one(ConsultGroup g) => {if (state.selected[g] != null) state.selected[g]!};
    return ConsultantSelection(
      includeUserInfo: state.includeUserInfo,
      includeMacroWeather: state.includeMacroWeather,
      deviceIds: one(ConsultGroup.devices),
      leafScans: one(ConsultGroup.leafScans),
      soilScans: one(ConsultGroup.soilScans),
      cropRecs: one(ConsultGroup.cropRecs),
      yieldPreds: one(ConsultGroup.yieldPreds),
      satellites: one(ConsultGroup.satellites),
      aerialPalms: one(ConsultGroup.aerialPalms),
    );
  }

  /// `sendToBackend`: start the task, then poll.
  Future<String> _sendToBackend(List<ChatMessage> messages, String lang) async {
    try {
      final taskId = await _repo.start(
        userId: _api.userId ?? 0,
        history: messages,
        selection: _selection,
        lang: lang,
      );
      AppEvents.emit(const RefreshCredits());
      for (var attempt = 1; attempt <= 60; attempt++) {
        await Future<void>.delayed(pollInterval);
        if (isClosed) return timeoutSentinel;
        if (attempt == 5) {
          emit(state.copyWith(
            customLoadingText: lang == 'ar'
                ? 'جاري المعالجة. يرجى الانتظار بينما نقوم بالتحليل في الخلفية...'
                : 'The AI servers are processing your complex data. This may take up to a minute...',
          ));
        }
        final status = await _repo.pollStatus(taskId);
        if (status.isDone) {
          emit(state.copyWith(customLoadingText: ''));
          return status.answer ?? '';
        }
        if (status.isFailed) throw Exception(status.error ?? 'AI Task Failed');
      }
      emit(state.copyWith(customLoadingText: ''));
      return timeoutSentinel;
    } catch (e) {
      if (!isClosed) emit(state.copyWith(customLoadingText: ''));
      rethrow;
    }
  }

  /// `fetchWithAutoRetry`: any error → toast + the connection-error string.
  Future<String> _fetch(List<ChatMessage> messages, String lang) async {
    try {
      return await _sendToBackend(messages, lang);
    } catch (_) {
      if (!isClosed) {
        emit(state.withToast(lang == 'ar'
            ? 'الخوادم عليها ضغط حالياً. يرجى المحاولة مرة أخرى.'
            : 'Servers are under high load or an error occurred. Please try again.'));
      }
      return connectionError;
    }
  }

  /// `updateConsultantReport`: skips message 0; user turns get "Farmer: ".
  void _report(List<ChatMessage> history) {
    final rest = history.length > 1 ? history.sublist(1) : const <ChatMessage>[];
    final text = rest.map((m) => m.isUser ? 'Farmer: ${m.content}' : m.content).join('\n\n');
    _api.reports.record('consultant', {'ai_consultant_text': text});
  }

  /// `startAnalysis` (also the header Retry).
  Future<void> startAnalysis(String lang) async {
    if (state.loading) return;
    _historyLang = lang;
    emit(state.copyWith(loading: true, history: const []));
    final prompt = lang == 'ar'
        ? 'يرجى تحليل بيانات مزرعتي المحددة وتقديم تقرير مفصل.'
        : 'Please analyze my selected farm data and provide a detailed report.';
    final userMsg = ChatMessage(role: 'user', content: prompt, originalLang: lang);
    final answer = await _fetch([userMsg], lang);
    if (isClosed) return;
    if (answer == timeoutSentinel || answer == connectionError || answer.contains('high traffic')) {
      emit(state
          .withToast(lang == 'ar'
              ? 'فشل الاتصال بالخادم بعد المحاولات. يرجى المحاولة لاحقاً.'
              : 'Connection failed after multiple retries. Please try again later.')
          .copyWith(history: const [], loading: false));
      return;
    }
    final history = [userMsg, ChatMessage(role: 'assistant', content: answer, originalLang: lang)];
    emit(state.copyWith(history: history, loading: false));
    _report(history);
  }

  /// `sendMessage`; returns the input to put back on timeout.
  Future<String?> send(String input, String lang) async {
    if (input.trim().isEmpty || state.loading) return null;
    final previous = state.history;
    final newHistory = [...previous, ChatMessage(role: 'user', content: input, originalLang: lang)];
    emit(state.copyWith(loading: true, history: newHistory));
    final answer = await _fetch(newHistory, lang);
    if (isClosed) return null;
    if (answer == timeoutSentinel) {
      emit(state
          .withToast(lang == 'ar'
              ? 'فشل الاتصال بالخادم بعد دقيقة من المحاولات. يرجى المحاولة لاحقاً.'
              : 'Connection failed after 1 minute of retries. Please try again later.')
          .copyWith(history: previous, loading: false));
      return input;
    }
    final finalHistory = [...newHistory, ChatMessage(role: 'assistant', content: answer, originalLang: lang)];
    emit(state.copyWith(history: finalHistory, loading: false));
    _report(finalHistory);
    return null;
  }

  /// Language switch: restore originals or re-translate assistant messages.
  Future<void> switchLang(String lang) async {
    if (state.history.length > 1 && _historyLang != lang) {
      emit(state.copyWith(loading: true));
      final out = <ChatMessage>[];
      for (final m in state.history) {
        if (m.isUser) {
          out.add(m);
        } else if (m.originalLang == lang) {
          out.add(m.withContent(m.originalContent));
        } else {
          out.add(m.withContent(await TextTranslator.translate(m.originalContent, lang)));
        }
      }
      if (isClosed) return;
      emit(state.copyWith(history: out, loading: false));
      _report(out);
    }
    _historyLang = lang;
  }
}
