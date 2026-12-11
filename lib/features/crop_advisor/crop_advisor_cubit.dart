import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/image_guards.dart';
import '../../core/utils/translate.dart';
import '../ai_models/ai_helpers.dart';
import '../ai_models/ai_parsers.dart';

class CropAdvisorState extends Equatable {
  const CropAdvisorState({
    this.loadingSoil = false,
    this.soilType = '',
    this.soilStream = '',
    this.soilThinking = '',
    this.isSoilThinking = false,
    this.isSoilComplete = false,
    this.loadingCrops = false,
    this.stream = '',
    this.thinking = '',
    this.isThinking = false,
    this.isStreaming = false,
    this.isComplete = false,
    this.hasError = false,
    this.errorMessage = '',
    this.alert,
    this.alertSeq = 0,
  });

  final bool loadingSoil;

  /// Value forwarded as `soil_type` to `/recommend-crops`.
  final String soilType;
  final String soilStream;
  final String soilThinking;
  final bool isSoilThinking;
  final bool isSoilComplete;

  final bool loadingCrops;
  final String stream;
  final String thinking;
  final bool isThinking;
  final bool isStreaming;
  final bool isComplete;
  final bool hasError;
  final String errorMessage;

  /// One-shot `alert()` text; shown when [alertSeq] changes.
  final String? alert;
  final int alertSeq;

  CropAdvisorState copyWith({
    bool? loadingSoil,
    String? soilType,
    String? soilStream,
    String? soilThinking,
    bool? isSoilThinking,
    bool? isSoilComplete,
    bool? loadingCrops,
    String? stream,
    String? thinking,
    bool? isThinking,
    bool? isStreaming,
    bool? isComplete,
    bool? hasError,
    String? errorMessage,
  }) => CropAdvisorState(
    loadingSoil: loadingSoil ?? this.loadingSoil,
    soilType: soilType ?? this.soilType,
    soilStream: soilStream ?? this.soilStream,
    soilThinking: soilThinking ?? this.soilThinking,
    isSoilThinking: isSoilThinking ?? this.isSoilThinking,
    isSoilComplete: isSoilComplete ?? this.isSoilComplete,
    loadingCrops: loadingCrops ?? this.loadingCrops,
    stream: stream ?? this.stream,
    thinking: thinking ?? this.thinking,
    isThinking: isThinking ?? this.isThinking,
    isStreaming: isStreaming ?? this.isStreaming,
    isComplete: isComplete ?? this.isComplete,
    hasError: hasError ?? this.hasError,
    errorMessage: errorMessage ?? this.errorMessage,
    alert: alert,
    alertSeq: alertSeq,
  );

  CropAdvisorState withAlert(String message) => CropAdvisorState(
    loadingSoil: loadingSoil,
    soilType: soilType,
    soilStream: soilStream,
    soilThinking: soilThinking,
    isSoilThinking: isSoilThinking,
    isSoilComplete: isSoilComplete,
    loadingCrops: loadingCrops,
    stream: stream,
    thinking: thinking,
    isThinking: isThinking,
    isStreaming: isStreaming,
    isComplete: isComplete,
    hasError: hasError,
    errorMessage: errorMessage,
    alert: message,
    alertSeq: alertSeq + 1,
  );

  @override
  List<Object?> get props => [
    loadingSoil, soilType, soilStream, soilThinking, isSoilThinking, isSoilComplete,
    loadingCrops, stream, thinking, isThinking, isStreaming, isComplete, hasError, errorMessage,
    alert, alertSeq,
  ];
}

/// Web `views/CropRecommendView.js`: soil photo → `/classify-soil` (stream +
/// structured call), environment inputs → `/recommend-crops` (stream).
class CropAdvisorCubit extends Cubit<CropAdvisorState> {
  CropAdvisorCubit(this._api) : super(const CropAdvisorState());

  final ApiClient _api;
  final SseRun _soilRun = SseRun();
  final SseRun _recRun = SseRun();

  static String _connectError(Object e) =>
      e is AppException && e.statusCode != null ? 'Failed to connect to AI engine' : (e is AppException ? e.message : '$e');

  /// `handleSoilUpload`.
  Future<void> classifySoil(Uint8List imageBytes, {required String lang}) async {
    if (state.loadingSoil) return;
    emit(state.copyWith(
      loadingSoil: true,
      soilStream: '',
      soilThinking: '',
      isSoilThinking: true,
      isSoilComplete: false,
    ));
    try {
      final compressed = compressImage(imageBytes);
      final dataUrl = toDataUrl(compressed, mime: sniffImageMime(compressed));
      final uid = _api.userId;
      final payload = <String, dynamic>{
        'image_base64': dataUrl,
        'lang': lang,
        'stream': true,
        'user_id': ?uid,
      };
      var clean = '';
      try {
        await _soilRun.run(_api.streamSse('/classify-soil', body: payload), (ev) {
          if (isClosed || ev.error != null) return; // errors are skipped, as on the web
          if (ev.reasoning != null && ev.reasoning!.isNotEmpty) {
            emit(state.copyWith(soilThinking: state.soilThinking + ev.reasoning!));
          } else if (ev.content != null && ev.content!.isNotEmpty) {
            clean += ev.content!;
            emit(state.copyWith(soilStream: state.soilStream + ev.content!, isSoilThinking: false));
          }
        });
      } catch (e) {
        throw AppException(_connectError(e));
      }
      if (isClosed) return;
      emit(state.copyWith(isSoilComplete: true, isSoilThinking: false));

      // Structured classification for the report (`stream: false`).
      Map<String, dynamic>? structured;
      try {
        final res = await _api.post('/classify-soil', body: {...payload, 'stream': false});
        if (res is Map && res['soil_type'] != null && '${res['soil_type']}'.isNotEmpty) {
          final conf = (res['confidence'] is num)
              ? (res['confidence'] as num).toDouble()
              : double.tryParse('${res['confidence']}') ?? 0;
          if (conf > 0) structured = {'soil_type': '${res['soil_type']}'.trim(), 'confidence': conf};
        }
      } catch (_) {}
      final trimmed = clean.trim();
      final soil = structured ??
          {'soil_type': trimmed.length > 160 ? trimmed.substring(0, 160) : trimmed, 'confidence': 0};
      if (isClosed) return;
      emit(state.copyWith(soilType: '${soil['soil_type']}'));

      String? capped;
      try {
        capped = capDataUrl(dataUrl);
      } catch (_) {}
      if ('${soil['soil_type']}'.isNotEmpty) {
        _api.reports.record('soil', {
          'soil_classification': soil,
          'soil_input_image_base64': capped,
          'soil_ai_text': clean,
        }, lang: lang);
      }
    } catch (e) {
      if (isClosed) return;
      emit(state.withAlert('Error: ${e is AppException ? e.message : e}'));
    } finally {
      if (!isClosed) emit(state.copyWith(loadingSoil: false, isSoilThinking: false));
    }
  }

  /// "Clear": drop the photo and the detected soil type.
  void clearSoil() => emit(state.copyWith(soilType: ''));

  /// Soil panel "New analysis".
  void resetSoilStream() => emit(state.copyWith(soilStream: '', soilThinking: '', isSoilComplete: false));

  /// `handleRecommendation`.
  Future<void> recommend({
    required Map<String, num> inputs,
    required Map<String, dynamic> context,
    required String lang,
  }) async {
    if (state.loadingCrops) return;
    final soil = state.soilType.isNotEmpty
        ? state.soilType
        : ('${context['soilType'] ?? ''}'.isNotEmpty ? '${context['soilType']}' : 'Not specified');
    emit(state.copyWith(
      loadingCrops: true,
      isStreaming: true,
      isThinking: true,
      stream: '',
      thinking: '',
      isComplete: false,
      hasError: false,
    ));
    final water = num.tryParse('${context['waterQuantity'] ?? ''}');
    final payload = <String, dynamic>{
      'user_id': _api.userId,
      'N': inputs['N'],
      'P': inputs['P'],
      'K': inputs['K'],
      'temperature': inputs['temp'],
      'humidity': inputs['hum'],
      'ph': inputs['ph'],
      'rainfall': (water != null && water != 0) ? water.truncate() : 100,
      'soil_type': soil,
      'lang': lang,
      'stream': true,
      'context': context,
    };
    var full = '';
    String? streamErr;
    try {
      try {
        await _recRun.run(_api.streamSse('/recommend-crops', body: payload), (ev) {
          if (isClosed) return;
          if (ev.error != null) {
            final msg = ev.error!.isEmpty ? 'AI stream error' : ev.error!;
            streamErr = msg.length > 200 ? msg.substring(0, 200) : msg;
            emit(state.copyWith(hasError: true, errorMessage: ev.error));
          } else if (ev.reasoning != null && ev.reasoning!.isNotEmpty) {
            emit(state.copyWith(thinking: state.thinking + ev.reasoning!));
          } else if (ev.content != null && ev.content!.isNotEmpty) {
            full += ev.content!;
            emit(state.copyWith(stream: state.stream + ev.content!));
          }
        });
      } catch (e) {
        throw AppException(_connectError(e));
      }
      if (isClosed) return;
      emit(state.copyWith(isComplete: true, isThinking: false));
      if (streamErr == null && full.trim().isNotEmpty) {
        _api.reports.record('crop', {
          'crop_inputs': payload,
          'crop_recommendations': [for (final r in parseCropRecommendations(full)) r.toJson()],
          'crop_ai_text': full,
        }, lang: lang);
      }
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(hasError: true, errorMessage: e is AppException ? e.message : '$e'));
    } finally {
      if (!isClosed) emit(state.copyWith(loadingCrops: false, isStreaming: false));
    }
  }

  /// Result panel "New analysis".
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
    _soilRun.cancel();
    _recRun.cancel();
    return super.close();
  }
}
