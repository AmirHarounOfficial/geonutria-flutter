import 'dart:math' as math;
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/api_client.dart';
import 'data/satellite_models.dart';
import 'data/satellite_repository.dart';

class SatelliteState extends Equatable {
  const SatelliteState({
    this.loading = false,
    this.result,
    this.aerial = const [],
    this.alert,
    this.alertSeq = 0,
  });

  final bool loading;
  final SatelliteResult? result;
  final List<AerialItem> aerial;
  final String? alert;
  final int alertSeq;

  SatelliteState copyWith({
    bool? loading,
    SatelliteResult? result,
    bool clearResult = false,
    List<AerialItem>? aerial,
  }) => SatelliteState(
    loading: loading ?? this.loading,
    result: clearResult ? null : (result ?? this.result),
    aerial: aerial ?? this.aerial,
    alert: alert,
    alertSeq: alertSeq,
  );

  SatelliteState withAlert(String msg) =>
      SatelliteState(loading: loading, result: result, aerial: aerial, alert: msg, alertSeq: alertSeq + 1);

  @override
  List<Object?> get props => [loading, result, aerial, alert, alertSeq];
}

/// Web `views/SatelliteView.js`: analysis with a 3 × 35-day search window
/// and the sequential aerial palm-count queue.
class SatelliteCubit extends Cubit<SatelliteState> {
  SatelliteCubit(this._api, {SatelliteRepository? repo})
    : _repo = repo ?? SatelliteRepository(_api),
      super(const SatelliteState());

  final ApiClient _api;
  final SatelliteRepository _repo;

  static const chunkSizeDays = 35;
  static const maxAttempts = 3;

  /// Spherical shoelace area (R = 6371 km) of `[lat, lon]` points, km².
  static double polygonAreaKm2(List<List<double>> coords) {
    var area = 0.0;
    const r = 6371.0;
    for (var i = 0; i < coords.length; i++) {
      final j = (i + 1) % coords.length;
      final lon1 = coords[i][1] * math.pi / 180;
      final lat1 = coords[i][0] * math.pi / 180;
      final lon2 = coords[j][1] * math.pi / 180;
      final lat2 = coords[j][0] * math.pi / 180;
      area += (lon2 - lon1) * (math.sin(lat1) + math.sin(lat2)) / 2;
    }
    return (area * r * r).abs();
  }

  /// Polygon checks run only in draw mode (web `runAnalysis`); returns the
  /// alert to show, or null.
  static String? validatePolygon(List<List<double>> coords, {required bool isAr}) {
    if (coords.length < 3) {
      return isAr ? 'حدد 3 نقاط على الأقل لحدود الأرض.' : 'Please select at least 3 points for the polygon.';
    }
    if (polygonAreaKm2(coords) < 1.0) {
      return 'صوره القمر اقل مساحه لها للصوره الواحده الواضحه لازم تكون 1 كيلو، كبر مساحه الشكل الي مختاره';
    }
    return null;
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// [params]: lat, lon, radius_km, compare_value, compare_unit, polygon_coords.
  Future<void> analyze(Map<String, dynamic> params, DateTime endDate, {required String lang}) async {
    if (state.loading) return;
    emit(state.copyWith(loading: true, clearResult: true));
    var success = false;
    for (var i = 0; i < maxAttempts; i++) {
      final chunkEnd = DateTime(endDate.year, endDate.month, endDate.day - i * chunkSizeDays);
      final chunkStart = DateTime(chunkEnd.year, chunkEnd.month, chunkEnd.day - chunkSizeDays);
      try {
        final json = await _repo.analyze({
          ...params,
          'max_cloud_cover': 10,
          'start_date': _ymd(chunkStart),
          'end_date': _ymd(chunkEnd),
          'user_id': _api.userId,
        });
        if (json['status'] == 'success') {
          success = true;
          final result = SatelliteResult.fromJson(json);
          if (isClosed) return;
          emit(state.copyWith(result: result));
          final area = result.areaKm2;
          _api.reports.record('satellite', {
            'satellite_data': {'rgb': json['rgb'], ...result.indicesRaw},
            'sat_date_current': result.dateCurrent ?? 'N/A',
            'sat_date_past': result.datePast ?? 'N/A',
            'satellite_area': area == null || area.isNaN ? 0 : area,
          }, lang: lang);
          break;
        }
      } catch (_) {
        // Try the previous window.
      }
    }
    if (isClosed) return;
    if (!success) {
      emit(state.copyWith(loading: false).withAlert('لم يتم العثور على صور واضحة (خالية من السحب) لهذه المنطقة خلال الـ 3 شهور الماضية.'));
    } else {
      emit(state.copyWith(loading: false));
    }
  }

  void addAerial(List<AerialItem> items) => emit(state.copyWith(aerial: [...state.aerial, ...items]));

  void clearAerial() => emit(state.copyWith(aerial: const []));

  /// Process pending photos one after another.
  Future<void> runCount() async {
    for (var i = 0; i < state.aerial.length; i++) {
      if (isClosed) return;
      final item = state.aerial[i];
      if (item.status != 'pending') continue;
      _setItem(i, item.copyWith(status: 'processing'));
      try {
        final json = await _repo.countPalms(Uint8List.fromList(item.bytes), item.name);
        if (json['status'] == 'success') {
          final count = json['palm_count'];
          _setItem(i, item.copyWith(
            status: 'success',
            count: count is num ? count.toInt() : int.tryParse('$count') ?? 0,
            annotatedImage: json['annotated_image'] as String?,
          ));
        }
      } catch (_) {
        _setItem(i, item.copyWith(status: 'error'));
      }
    }
  }

  void _setItem(int i, AerialItem item) {
    if (isClosed || i >= state.aerial.length) return;
    final list = [...state.aerial];
    list[i] = item;
    emit(state.copyWith(aerial: list));
  }
}
