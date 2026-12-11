import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/image_guards.dart';

/// One queued leaf photo (web LeafDoctorView item).
class LeafItem extends Equatable {
  const LeafItem({
    required this.id,
    required this.bytes,
    required this.name,
    this.status = 'pending',
    this.diagnosis,
    this.confidence,
    this.glowImage,
    this.errorMsg,
  });

  final String id;
  final Uint8List bytes;
  final String name;

  /// pending | processing | success | error
  final String status;
  final String? diagnosis;
  final dynamic confidence;
  final String? glowImage;
  final String? errorMsg;

  LeafItem copyWith({String? status, String? diagnosis, dynamic confidence, String? glowImage, String? errorMsg}) => LeafItem(
    id: id,
    bytes: bytes,
    name: name,
    status: status ?? this.status,
    diagnosis: diagnosis ?? this.diagnosis,
    confidence: confidence ?? this.confidence,
    glowImage: glowImage ?? this.glowImage,
    errorMsg: errorMsg ?? this.errorMsg,
  );

  @override
  List<Object?> get props => [id, status, diagnosis, confidence, glowImage, errorMsg];
}

class LeafDoctorState extends Equatable {
  const LeafDoctorState({this.plantType = 'general', this.items = const [], this.isProcessing = false});

  /// general | palm
  final String plantType;
  final List<LeafItem> items;
  final bool isProcessing;

  LeafDoctorState copyWith({String? plantType, List<LeafItem>? items, bool? isProcessing}) => LeafDoctorState(
    plantType: plantType ?? this.plantType,
    items: items ?? this.items,
    isProcessing: isProcessing ?? this.isProcessing,
  );

  @override
  List<Object?> get props => [plantType, items, isProcessing];
}

class _Outcome {
  const _Outcome(this.ok, this.item, {this.diagnosis, this.confidence, this.glowImage, this.leavesDetected, this.error});
  final bool ok;
  final LeafItem item;
  final String? diagnosis;
  final dynamic confidence;
  final String? glowImage;
  final num? leavesDetected;
  final String? error;
}

/// Web `views/LeafDoctorView.js`: a queue of photos processed one after
/// another — palm: `/diagnose-palm-disease`; general: `/segment-general-leaf`
/// then `/diagnose-leaf`.
class LeafDoctorCubit extends Cubit<LeafDoctorState> {
  LeafDoctorCubit(this._api) : super(const LeafDoctorState());

  final ApiClient _api;
  int _seq = 0;

  void setPlantType(String type) => emit(state.copyWith(plantType: type));

  void addImages(List<(Uint8List, String)> files) {
    final added = [
      for (final (bytes, name) in files)
        LeafItem(id: '${DateTime.now().microsecondsSinceEpoch}-${_seq++}', bytes: bytes, name: name),
    ];
    emit(state.copyWith(items: [...state.items, ...added]));
  }

  void reset() => emit(state.copyWith(items: const [], isProcessing: false));

  static String _plain(dynamic m) => '${m ?? ''}'.replaceAll('**', '').trim();

  /// Same rule as the web: a `not_agri` message, otherwise [noLeaves].
  static String _errorText(Map json, String noLeaves) {
    final msg = json['not_agri'] == true ? _plain(json['message']) : '';
    return msg.isNotEmpty ? msg : noLeaves;
  }

  Future<Map> _post(String path, LeafItem item) async {
    final mime = sniffImageMime(item.bytes).split('/');
    final data = await _api.upload(
      path,
      files: {
        'file': MultipartFile.fromBytes(item.bytes,
            filename: item.name.isEmpty ? 'leaf.jpg' : item.name, contentType: DioMediaType(mime.first, mime.last)),
      },
      fields: {'user_id': ?_api.userId},
    );
    return data is Map ? data : const {};
  }

  /// `processImages`. [noLeaves] is `t.leaf.noLeaves` in the current language.
  Future<void> process({required String noLeaves, required String lang}) async {
    if (state.isProcessing) return;
    emit(state.copyWith(isProcessing: true));
    final outcomes = <_Outcome>[];
    final palm = state.plantType == 'palm';
    for (var i = 0; i < state.items.length; i++) {
      if (isClosed) return;
      final item = state.items[i];
      if (item.status != 'pending') continue;
      _set(item.id, (it) => it.copyWith(status: 'processing'));
      try {
        String? diagnosis;
        dynamic confidence;
        String? glow;
        num? leaves;
        if (palm) {
          final json = await _post('/diagnose-palm-disease', item);
          if (json['status'] == 'error') throw AppException(_errorText(json, noLeaves));
          diagnosis = json['diagnosis']?.toString();
          confidence = json['diagnosis_confidence'];
          glow = json['isolated_mask_image'] as String?;
        } else {
          final seg = await _post('/segment-general-leaf', item);
          if (seg['status'] == 'error') throw AppException(_errorText(seg, noLeaves));
          glow = seg['isolated_mask_image'] as String?;
          final count = seg['leaves_detected'];
          leaves = count is num ? count : num.tryParse('${count ?? ''}');
          final res = await _post('/diagnose-leaf', item);
          if (res['status'] == 'error') throw AppException(_errorText(res, noLeaves));
          diagnosis = res['diagnosis']?.toString();
          confidence = res['confidence'];
        }
        _set(item.id, (it) => it.copyWith(status: 'success', diagnosis: diagnosis ?? '', confidence: confidence, glowImage: glow));
        outcomes.add(_Outcome(true, item, diagnosis: diagnosis, confidence: confidence, glowImage: glow, leavesDetected: leaves));
      } catch (e) {
        var msg = e is AppException ? e.message : '$e';
        if (msg.isEmpty) msg = noLeaves;
        _set(item.id, (it) => it.copyWith(status: 'error', errorMsg: msg));
        outcomes.add(_Outcome(false, item, error: msg));
      }
    }
    _commitReport(outcomes, lang);
    if (!isClosed) emit(state.copyWith(isProcessing: false));
  }

  void _set(String id, LeafItem Function(LeafItem) f) {
    if (isClosed) return;
    emit(state.copyWith(items: [for (final it in state.items) it.id == id ? f(it) : it]));
  }

  /// Web `commitLeafReport`: first success (else first outcome), photo and
  /// mask capped to 1280 px / 700 KB. Only a successful run is recorded.
  void _commitReport(List<_Outcome> outcomes, String lang) {
    if (outcomes.isEmpty) return;
    final chosen = outcomes.firstWhere((o) => o.ok, orElse: () => outcomes.first);
    if (!chosen.ok) return;
    String? input;
    String? mask;
    try {
      input = capDataUrl(toDataUrl(chosen.item.bytes, mime: sniffImageMime(chosen.item.bytes)));
    } catch (_) {}
    try {
      final g = chosen.glowImage;
      if (g != null && g.startsWith('data:image')) mask = capDataUrl(g);
    } catch (_) {}
    final raw = chosen.confidence;
    final c = raw is num ? raw.toDouble() : double.tryParse('${raw ?? ''}');
    _api.reports.record('leaf', {
      'leaf_diagnosis': {
        'diagnosis': chosen.diagnosis ?? '',
        'confidence': c == null || !c.isFinite ? 0 : (c * 100).round() / 100,
        'leaves_detected': chosen.leavesDetected,
        'mask_image_base64': mask,
      },
      'leaf_input_image_base64': input,
    }, lang: lang);
  }
}
