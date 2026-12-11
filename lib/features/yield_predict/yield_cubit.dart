import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/translate.dart';
import '../ai_models/ai_helpers.dart';
import '../ai_models/ai_parsers.dart';

class YieldState extends Equatable {
  const YieldState({
    this.loading = false,
    this.stream = '',
    this.thinking = '',
    this.isThinking = false,
    this.isStreaming = false,
    this.isComplete = false,
    this.hasError = false,
    this.errorMessage = '',
  });

  final bool loading;
  final String stream;
  final String thinking;
  final bool isThinking;
  final bool isStreaming;
  final bool isComplete;
  final bool hasError;
  final String errorMessage;

  YieldState copyWith({
    bool? loading,
    String? stream,
    String? thinking,
    bool? isThinking,
    bool? isStreaming,
    bool? isComplete,
    bool? hasError,
    String? errorMessage,
  }) => YieldState(
    loading: loading ?? this.loading,
    stream: stream ?? this.stream,
    thinking: thinking ?? this.thinking,
    isThinking: isThinking ?? this.isThinking,
    isStreaming: isStreaming ?? this.isStreaming,
    isComplete: isComplete ?? this.isComplete,
    hasError: hasError ?? this.hasError,
    errorMessage: errorMessage ?? this.errorMessage,
  );

  @override
  List<Object?> get props => [loading, stream, thinking, isThinking, isStreaming, isComplete, hasError, errorMessage];
}

/// Web `views/YieldPredictionView.js`: `/predict-yield` stream + report.
class YieldCubit extends Cubit<YieldState> {
  YieldCubit(this._api) : super(const YieldState());

  final ApiClient _api;
  final SseRun _run = SseRun();

  /// The LLM answers in kg/acre; the report's canonical unit is kg/hectare.
  static const acreToHectare = 2.4710538;

  /// Web `yield_prediction` from the parsed range.
  static Map<String, dynamic> yieldPrediction(String fullText) {
    final range = parseYieldRange(fullText);
    if (range == null) return {'predicted_yield_kg_per_ha': null, 'unit': 'kg/ha', 'parsed': false};
    final factor = range.unit == 'kg/ha' ? 1 : acreToHectare;
    num clean(double v) => v == v.roundToDouble() ? v.toInt() : v;
    return {
      'predicted_yield_kg_per_ha': (((range.low + range.high) / 2) * factor).round(),
      'unit': 'kg/ha',
      'range_low_kg_per_ha': (range.low * factor).round(),
      'range_high_kg_per_ha': (range.high * factor).round(),
      'source_unit': range.unit,
      'source_low': clean(range.low),
      'source_high': clean(range.high),
      'parsed': true,
    };
  }

  /// `handlePredict`. [inputs] holds N, P, K, Temperature, Humidity, pH.
  Future<void> predict({
    required Map<String, num> inputs,
    required Map<String, dynamic> context,
    required String lang,
    String defaultCrop = 'rice',
    int defaultRainfall = 1200,
  }) async {
    if (state.loading) return;
    emit(state.copyWith(
      loading: true,
      isStreaming: true,
      isThinking: true,
      stream: '',
      thinking: '',
      isComplete: false,
      hasError: false,
    ));
    final crop = '${context['cropType'] ?? ''}';
    final water = num.tryParse('${context['waterQuantity'] ?? ''}');
    final yieldInputs = <String, dynamic>{
      'Crop': crop.isNotEmpty ? crop : defaultCrop,
      'Rainfall': (water != null && water != 0) ? water.truncate() : defaultRainfall,
      'N': (inputs['N'] ?? 0).truncate(),
      'P': (inputs['P'] ?? 0).truncate(),
      'K': (inputs['K'] ?? 0).truncate(),
      'Temperature': (inputs['Temperature'] ?? 0).truncate(),
      'Humidity': (inputs['Humidity'] ?? 0).truncate(),
      'pH': (inputs['pH'] ?? 0).toDouble(),
    };
    var full = '';
    String? streamError;
    try {
      try {
        await _run.run(
          _api.streamSse('/predict-yield', body: {
            'user_id': _api.userId,
            ...yieldInputs,
            'lang': lang,
            'stream': true,
            'context': context,
          }),
          (ev) {
            if (isClosed) return;
            if (ev.error != null) {
              streamError = ev.error;
              emit(state.copyWith(hasError: true, errorMessage: ev.error));
            } else if (ev.reasoning != null && ev.reasoning!.isNotEmpty) {
              emit(state.copyWith(thinking: state.thinking + ev.reasoning!));
            } else if (ev.content != null && ev.content!.isNotEmpty) {
              // First visible token means the model is past its scratch-pad.
              full += ev.content!;
              emit(state.copyWith(isThinking: false, stream: state.stream + ev.content!));
            }
          },
        );
      } catch (e) {
        throw AppException(
          e is AppException && e.statusCode != null ? 'Failed to connect to AI engine' : (e is AppException ? e.message : '$e'),
        );
      }
      if (isClosed) return;
      emit(state.copyWith(isComplete: true, isThinking: false));
      if (streamError == null) {
        _api.reports.record('yield', {
          'yield_inputs': yieldInputs,
          'yield_prediction': yieldPrediction(full),
          'yield_ai_text': full,
        }, lang: lang);
      }
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(hasError: true, errorMessage: e is AppException ? e.message : '$e'));
    } finally {
      if (!isClosed) emit(state.copyWith(loading: false, isStreaming: false));
    }
  }

  void resetAnalysis() => emit(state.copyWith(stream: '', thinking: '', isComplete: false));

  /// Language switch after completion: re-translate the answer and thinking.
  Future<void> retranslate(String lang) async {
    if (!state.isComplete || state.stream.isEmpty || state.isStreaming) return;
    final src = state.stream;
    final srcThinking = state.thinking;
    emit(state.copyWith(isStreaming: true));
    final translated = await TextTranslator.translate(src, lang);
    final thinking = srcThinking.isEmpty ? '' : await TextTranslator.translate(srcThinking, lang);
    if (isClosed) return;
    emit(state.copyWith(
      stream: state.stream == src ? translated : null,
      thinking: state.thinking == srcThinking ? thinking : null,
      isStreaming: false,
    ));
  }

  @override
  Future<void> close() {
    _run.cancel();
    return super.close();
  }
}
