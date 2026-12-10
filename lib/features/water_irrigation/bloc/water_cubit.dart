import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/localization/app_lang.dart';
import '../../../core/validation/validation_rules.dart';
import '../data/water_models.dart';
import '../data/water_repository.dart';

/// One-shot messages the web shows with `alert()`.
enum WaterAlert { selectLocationFirst, weatherFailed }

/// Error code for "Failed to calculate water" (localised in the UI so it
/// follows the language switch); any other error is shown verbatim.
const String waterCalcFailed = 'calc_failed';

class WaterState extends Equatable {
  const WaterState({
    this.contextLoading = false,
    this.weatherLoading = false,
    this.loading = false,
    this.farms = const [],
    this.selectedFarm = '',
    this.selectedDevice = '',
    this.selectedCrop = '',
    this.lat = 30.0444,
    this.lng = 31.2357,
    this.form = waterFormDefaults,
    this.formRev = 0,
    this.faoCropId = '',
    this.showManualParams = false,
    this.forecast,
    this.result,
    this.forecastResults,
    this.bestIndex,
    this.error,
  });

  final bool contextLoading;
  final bool weatherLoading;
  final bool loading;
  final List<WaterFarm> farms;
  final String selectedFarm;
  final String selectedDevice;
  final String selectedCrop;
  final double? lat;
  final double? lng;
  final Map<String, String> form;

  /// Bumped whenever the form is filled programmatically, so text fields resync.
  final int formRev;
  final String faoCropId;
  final bool showManualParams;
  final OpenMeteoDaily? forecast;
  final WaterResult? result;
  final List<ForecastDayResult>? forecastResults;
  final int? bestIndex;
  final String? error;

  WaterFarm? get activeFarm {
    for (final f in farms) {
      if (f.id == selectedFarm) return f;
    }
    return null;
  }

  ForecastDayResult? get bestDay =>
      (forecastResults != null && bestIndex != null && bestIndex! < forecastResults!.length) ? forecastResults![bestIndex!] : null;

  String f(String key) => form[key] ?? '';

  WaterState copyWith({
    bool? contextLoading,
    bool? weatherLoading,
    bool? loading,
    List<WaterFarm>? farms,
    String? selectedFarm,
    String? selectedDevice,
    String? selectedCrop,
    double? lat,
    double? lng,
    bool clearLat = false,
    bool clearLng = false,
    Map<String, String>? form,
    int? formRev,
    String? faoCropId,
    bool? showManualParams,
    OpenMeteoDaily? forecast,
    bool clearForecast = false,
    WaterResult? result,
    bool clearResult = false,
    List<ForecastDayResult>? forecastResults,
    int? bestIndex,
    bool clearForecastResults = false,
    String? error,
    bool clearError = false,
  }) =>
      WaterState(
        contextLoading: contextLoading ?? this.contextLoading,
        weatherLoading: weatherLoading ?? this.weatherLoading,
        loading: loading ?? this.loading,
        farms: farms ?? this.farms,
        selectedFarm: selectedFarm ?? this.selectedFarm,
        selectedDevice: selectedDevice ?? this.selectedDevice,
        selectedCrop: selectedCrop ?? this.selectedCrop,
        lat: clearLat ? null : (lat ?? this.lat),
        lng: clearLng ? null : (lng ?? this.lng),
        form: form ?? this.form,
        formRev: formRev ?? this.formRev,
        faoCropId: faoCropId ?? this.faoCropId,
        showManualParams: showManualParams ?? this.showManualParams,
        forecast: clearForecast ? null : (forecast ?? this.forecast),
        result: clearResult ? null : (result ?? this.result),
        forecastResults: clearForecastResults ? null : (forecastResults ?? this.forecastResults),
        bestIndex: clearForecastResults ? null : (bestIndex ?? this.bestIndex),
        error: clearError ? null : (error ?? this.error),
      );

  @override
  List<Object?> get props => [
        contextLoading, weatherLoading, loading, farms, selectedFarm, selectedDevice, selectedCrop, lat, lng,
        form, formRev, faoCropId, showManualParams, forecast, result, forecastResults, bestIndex, error,
      ];
}

/// Logic of the web `WaterIrrigationView` (auto-fill, Open-Meteo weather,
/// calculation and the 5-day best-day scoring).
class WaterCubit extends Cubit<WaterState> {
  WaterCubit(this._repo, {required this.userId}) : super(const WaterState());

  final WaterRepository _repo;
  final int? userId;
  final _alerts = StreamController<WaterAlert>.broadcast();

  Stream<WaterAlert> get alerts => _alerts.stream;

  void _alert(WaterAlert a) {
    if (!_alerts.isClosed) _alerts.add(a);
  }

  Future<void> loadContext() async {
    final uid = userId;
    if (uid == null) return;
    emit(state.copyWith(contextLoading: true));
    try {
      final farms = await _repo.context(uid);
      if (isClosed) return;
      emit(state.copyWith(farms: farms, selectedFarm: farms.isNotEmpty ? farms.first.id : state.selectedFarm));
    } catch (_) {
      // The web logs the failure only.
    } finally {
      if (!isClosed) emit(state.copyWith(contextLoading: false));
    }
  }

  /// Changing farm drops the 5-day forecast (it belongs to one location).
  void selectFarm(String id) {
    if (id == state.selectedFarm) return;
    emit(state.copyWith(selectedFarm: id, clearForecast: true));
  }

  void selectDevice(String id) => emit(state.copyWith(selectedDevice: id));
  void selectCrop(String id) => emit(state.copyWith(selectedCrop: id));

  void setField(String key, String value) =>
      emit(state.copyWith(form: {...state.form, key: value}));

  /// Selects-like fields update the controllers too.
  void setFieldAndSync(String key, String value) =>
      emit(state.copyWith(form: {...state.form, key: value}, formRev: state.formRev + 1));

  void toggleManualParams() => emit(state.copyWith(showManualParams: !state.showManualParams));

  void setCoords(double? lat, double? lng) => emit(state.copyWith(
        lat: lat,
        lng: lng,
        clearLat: lat == null,
        clearLng: lng == null,
      ));

  /// FAO crop select (`handleStandardCropSelect`).
  void selectFaoCrop(String cropId, {required bool isAr}) {
    if (cropId.isEmpty) return;
    FaoCrop? crop;
    for (final c in faoCrops) {
      if (c.id == cropId) crop = c;
    }
    if (crop == null) return;
    emit(state.copyWith(
      faoCropId: cropId,
      form: {
        ...state.form,
        'crop_type': isAr ? crop.nameAr : crop.nameEn,
        'kc': jsNum(crop.kc),
        'crop_tolerance_ec': jsNum(crop.toleranceEc),
      },
      formRev: state.formRev + 1,
    ));
  }

  /// "Analyze Farm & Prepare Data" (`handleAutoFill`), no API call.
  void autoFill() {
    final farm = state.activeFarm;
    if (farm == null) return;
    final form = Map<String, String>.from(state.form);
    final w = farm.weather;
    if (w != null) {
      String fx(double? v) => v == null ? '' : v.toStringAsFixed(1);
      form['t_min'] = fx(w.tMin);
      form['t_max'] = fx(w.tMax);
      form['t_mean'] = fx(w.tMean);
      form['rainfall'] = fx(w.rainfall);
      form['wind_speed'] = fx(w.windSpeed);
      form['rh_mean'] = fx(w.rhMean);
    }
    if (state.selectedDevice.isNotEmpty) {
      for (final d in farm.devices) {
        if (d.id != state.selectedDevice) continue;
        if ((d.soilEc ?? 0) > 0) form['soil_ec'] = d.soilEc!.toStringAsFixed(2);
        if ((d.soilMoisture ?? 0) > 0) form['soil_moisture'] = d.soilMoisture!.toStringAsFixed(1);
      }
    }
    if (state.selectedCrop.isNotEmpty) {
      for (final c in farm.crops) {
        if (c.id != state.selectedCrop) continue;
        form['crop_type'] = c.name;
        form['kc'] = (c.estimatedKc ?? 0).toStringAsFixed(2);
      }
    }
    emit(state.copyWith(form: form, formRev: state.formRev + 1, showManualParams: true));
  }

  /// "Confirm & Fetch Weather" (`handleFetchWeather`). Returns true when the
  /// map dialog should close.
  Future<bool> fetchWeather() async {
    final lat = state.lat, lng = state.lng;
    if (lat == null || lng == null || lat == 0 || lng == 0) {
      _alert(WaterAlert.selectLocationFirst);
      return false;
    }
    emit(state.copyWith(weatherLoading: true));
    try {
      final daily = await _repo.forecast(lat, lng);
      if (isClosed) return false;
      if (daily != null) {
        String v(List<double?> l) => jsNum(daily.at(l, 0));
        emit(state.copyWith(
          forecast: daily,
          form: {
            ...state.form,
            't_max': v(daily.tMax),
            't_min': v(daily.tMin),
            't_mean': v(daily.tMean),
            'rainfall': v(daily.precipitation),
            'wind_speed': v(daily.windMax),
          },
          formRev: state.formRev + 1,
          showManualParams: true,
        ));
        return true;
      }
      return false;
    } catch (_) {
      _alert(WaterAlert.weatherFailed);
      return false;
    } finally {
      if (!isClosed) emit(state.copyWith(weatherLoading: false));
    }
  }

  /// `parseFloat(x) || def` — empty, invalid and 0 fall back to [def].
  static double _pf(String s, double def) {
    final v = parseNum(s);
    if (v == null || v.isNaN || v == 0) return def;
    return v;
  }

  static double _score(double wind, double rain, WaterResult r) {
    var score = 100.0;
    if (wind > 20) {
      score -= 50;
    } else if (wind > 15) {
      score -= 20;
    }
    if (rain > r.etcMmDay) score += 50;
    score -= r.totalLitersPerHectare / 1000;
    return score;
  }

  /// "Calculate Smart Irrigation" (`handleCalculate`) with the 5-day loop.
  Future<void> calculate() async {
    emit(state.copyWith(loading: true, clearError: true, clearResult: true, clearForecastResults: true));

    var localForecast = state.forecast;
    if (localForecast == null) {
      try {
        var fLat = state.lat;
        var fLng = state.lng;
        final located = (state.activeFarm?.devices ?? const <WaterDevice>[]).where((d) => d.located).toList();
        WaterDevice? point;
        for (final d in located) {
          if (d.id == state.selectedDevice) point = d;
        }
        point ??= located.isNotEmpty ? located.first : null;
        if (point != null) {
          fLat = point.latitude;
          fLng = point.longitude;
        }
        if (fLat != null && fLng != null) {
          final daily = await _repo.forecast(fLat, fLng);
          if (daily != null) {
            localForecast = daily;
            if (!isClosed) emit(state.copyWith(forecast: daily));
          }
        }
      } catch (_) {}
    }
    if (isClosed) return;

    final form = state.form;
    final payload = <String, dynamic>{
      't_min': _pf(form['t_min'] ?? '', 0),
      't_max': _pf(form['t_max'] ?? '', 0),
      't_mean': _pf(form['t_mean'] ?? '', 0),
      'rh_mean': _pf(form['rh_mean'] ?? '', 50),
      'wind_speed': _pf(form['wind_speed'] ?? '', 0),
      'rainfall': _pf(form['rainfall'] ?? '', 0),
      'crop_type': form['crop_type'] ?? '',
      'kc': _pf(form['kc'] ?? '', 0.8),
      'soil_type': form['soil_type'] ?? '',
      'irrigation_efficiency': _pf(form['irrigation_efficiency'] ?? '', 0.9),
      'water_ec': _pf(form['water_ec'] ?? '', 1),
      'soil_ec': _pf(form['soil_ec'] ?? '', 2),
      'crop_tolerance_ec': _pf(form['crop_tolerance_ec'] ?? '', 3),
      'soil_moisture': (form['soil_moisture'] ?? '').isNotEmpty ? parseNum(form['soil_moisture']) : null,
      'lang': AppLang.current == 'en' ? 'en' : 'ar',
    };

    try {
      WaterResult data;
      try {
        data = await _repo.calculate(payload);
      } on AppException catch (e) {
        // Web: any non-OK response -> "Failed to calculate water"
        if (e.statusCode != null) throw const AppException(waterCalcFailed);
        rethrow;
      }
      if (isClosed) return;
      emit(state.copyWith(result: data));

      final fc = localForecast;
      if (fc != null && fc.time.length >= 5) {
        final results = <ForecastDayResult>[];
        for (var i = 0; i < 5; i++) {
          if (i == 0) {
            final wind = _pf(form['wind_speed'] ?? '', fc.at(fc.windMax, 0) ?? 0);
            final rain = _pf(form['rainfall'] ?? '', fc.at(fc.precipitation, 0) ?? 0);
            results.add(ForecastDayResult(date: fc.time[0], result: data, windSpeed: wind, rainfall: rain, score: _score(wind, rain, data)));
            continue;
          }
          final dayPayload = {
            ...payload,
            't_min': fc.at(fc.tMin, i) ?? 0,
            't_max': fc.at(fc.tMax, i) ?? 0,
            't_mean': fc.at(fc.tMean, i) ?? 0,
            'rainfall': fc.at(fc.precipitation, i) ?? 0,
            'wind_speed': fc.at(fc.windMax, i) ?? 0,
          };
          try {
            final day = await _repo.calculate(dayPayload);
            final wind = (dayPayload['wind_speed'] as num).toDouble();
            final rain = (dayPayload['rainfall'] as num).toDouble();
            results.add(ForecastDayResult(date: fc.time[i], result: day, windSpeed: wind, rainfall: rain, score: _score(wind, rain, day)));
          } catch (_) {
            // Web skips a day whose request failed.
          }
          if (isClosed) return;
        }
        if (results.isNotEmpty) {
          var best = 0;
          for (var i = 0; i < results.length; i++) {
            if (results[i].score > results[best].score) best = i;
          }
          emit(state.copyWith(forecastResults: results, bestIndex: best));
        }
      }
    } catch (e) {
      if (!isClosed) emit(state.copyWith(error: e is AppException ? e.message : '$e'));
    } finally {
      if (!isClosed) emit(state.copyWith(loading: false));
    }
  }

  @override
  Future<void> close() {
    _alerts.close();
    return super.close();
  }
}
