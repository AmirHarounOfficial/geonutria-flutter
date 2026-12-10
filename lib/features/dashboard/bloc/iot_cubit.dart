import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/network/app_events.dart';
import '../../../core/storage/secure_session.dart';
import '../../../core/utils/translate.dart';
import '../data/iot_models.dart';
import '../data/iot_repository.dart';
import '../data/sensor_defs.dart';
import '../../report/report_store.dart';

enum DataMode { live, manual }

const _unset = Object();

class IotState extends Equatable {
  IotState({
    this.mode = DataMode.live,
    this.devices = const [],
    this.hasCheckedDevices = false,
    this.selected,
    this.data,
    this.loading = false,
    Map<String, String>? manualInputs,
    this.manualLoading = false,
    this.manualResult,
    this.history = const [],
    this.loadingHistory = false,
    this.historyInterval = 'Live',
    this.weather,
    this.loadingWeather = false,
    this.showDiagnostics = false,
    this.ragContent = '',
    this.ragThinking = '',
    this.ragIsThinking = false,
    this.ragStreaming = false,
    this.ragComplete = false,
    this.ragError = false,
    this.ragErrorMsg = '',
  }) : manualInputs = manualInputs ?? defaultManualInputs;

  static final Map<String, String> defaultManualInputs = {
    for (final s in allSensors) s.key: formatNum(s.defaultManual),
  };

  static const historyIntervals = ['Live', 'Hours', 'Days', 'Weeks', 'Months', 'Years'];

  final DataMode mode;
  final List<Device> devices;
  final bool hasCheckedDevices;
  final Device? selected;
  final IotSnapshot? data;
  final bool loading;

  /// Raw text of each manual input ('' while the user is retyping).
  final Map<String, String> manualInputs;
  final bool manualLoading;
  final Diagnosis? manualResult;

  final List<HistoryRow> history;
  final bool loadingHistory;
  final String historyInterval;

  final WeatherNow? weather;
  final bool loadingWeather;

  final bool showDiagnostics;
  final String ragContent;
  final String ragThinking;
  final bool ragIsThinking;
  final bool ragStreaming;
  final bool ragComplete;
  final bool ragError;
  final String ragErrorMsg;

  bool get isManual => mode == DataMode.manual;

  /// Web `toNum`: '' / invalid → 0.
  double manualNum(String key) {
    final v = manualInputs[key];
    if (v == null || v.trim().isEmpty) return 0;
    return double.tryParse(v.trim()) ?? 0;
  }

  /// Web `numericManualInputs()`.
  Map<String, double> get numericManualInputs => {for (final k in manualInputs.keys) k: manualNum(k)};

  IotState copyWith({
    DataMode? mode,
    List<Device>? devices,
    bool? hasCheckedDevices,
    Object? selected = _unset,
    Object? data = _unset,
    bool? loading,
    Map<String, String>? manualInputs,
    bool? manualLoading,
    Object? manualResult = _unset,
    List<HistoryRow>? history,
    bool? loadingHistory,
    String? historyInterval,
    Object? weather = _unset,
    bool? loadingWeather,
    bool? showDiagnostics,
    String? ragContent,
    String? ragThinking,
    bool? ragIsThinking,
    bool? ragStreaming,
    bool? ragComplete,
    bool? ragError,
    String? ragErrorMsg,
  }) => IotState(
    mode: mode ?? this.mode,
    devices: devices ?? this.devices,
    hasCheckedDevices: hasCheckedDevices ?? this.hasCheckedDevices,
    selected: identical(selected, _unset) ? this.selected : selected as Device?,
    data: identical(data, _unset) ? this.data : data as IotSnapshot?,
    loading: loading ?? this.loading,
    manualInputs: manualInputs ?? this.manualInputs,
    manualLoading: manualLoading ?? this.manualLoading,
    manualResult: identical(manualResult, _unset) ? this.manualResult : manualResult as Diagnosis?,
    history: history ?? this.history,
    loadingHistory: loadingHistory ?? this.loadingHistory,
    historyInterval: historyInterval ?? this.historyInterval,
    weather: identical(weather, _unset) ? this.weather : weather as WeatherNow?,
    loadingWeather: loadingWeather ?? this.loadingWeather,
    showDiagnostics: showDiagnostics ?? this.showDiagnostics,
    ragContent: ragContent ?? this.ragContent,
    ragThinking: ragThinking ?? this.ragThinking,
    ragIsThinking: ragIsThinking ?? this.ragIsThinking,
    ragStreaming: ragStreaming ?? this.ragStreaming,
    ragComplete: ragComplete ?? this.ragComplete,
    ragError: ragError ?? this.ragError,
    ragErrorMsg: ragErrorMsg ?? this.ragErrorMsg,
  );

  @override
  List<Object?> get props => [
    mode, devices, hasCheckedDevices, selected, data, loading, manualInputs, manualLoading, manualResult,
    history, loadingHistory, historyInterval, weather, loadingWeather, showDiagnostics, ragContent,
    ragThinking, ragIsThinking, ragStreaming, ragComplete, ragError, ragErrorMsg,
  ];
}

/// `1` → "1", `6.5` → "6.5" (JS `String(Number)`).
String formatNum(num v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toString();
}

/// State and actions of the IoT dashboard (web `IoTView.js`).
class IotCubit extends Cubit<IotState> {
  IotCubit(this._repo, this._session) : super(IotState());

  final IotRepository _repo;
  final SecureSession _session;

  /// UI language ('ar' | 'en'), kept in sync by the screen.
  String lang = 'ar';

  /// Installed-sensor manifest, tagged with the device it describes.
  ({int? deviceId, List<String> sensors}) _manifest = (deviceId: null, sensors: const []);
  int _selectionGen = 0;
  StreamSubscription<dynamic>? _ragSub;
  int _ragGen = 0;
  Map<String, dynamic>? _lastWeatherReport;

  ReportStore get _reports => _repo.api.reports;

  String get _deviceKey => 'gn_last_device_${_repo.api.userId}';

  /// Mount: `GET /devices`, then auto-select the remembered device or the first.
  Future<void> loadDevices() async {
    if (_repo.api.userId == null) {
      emit(state.copyWith(hasCheckedDevices: true));
      return;
    }
    try {
      final devices = await _repo.getDevices();
      if (isClosed) return;
      emit(state.copyWith(devices: devices));
      if (devices.isNotEmpty && state.selected == null) {
        String? lastId;
        try {
          lastId = await _session.readValue(_deviceKey);
        } catch (_) {
          // Storage blocked: fall back to the first device.
        }
        if (isClosed) return;
        final pick = devices.firstWhere((d) => '${d.id}' == lastId, orElse: () => devices.first);
        if (state.selected == null) _select(pick);
      }
    } catch (_) {
      // Like the web: the screen falls back to its empty state.
    }
    if (!isClosed) emit(state.copyWith(hasCheckedDevices: true));
  }

  void setMode(DataMode mode) {
    if (mode != state.mode) emit(state.copyWith(mode: mode));
  }

  /// Device select: remembers it under `gn_last_device_<uid>`.
  void selectDevice(int id) {
    final d = state.devices.where((x) => x.id == id).firstOrNull;
    if (d == null) return;
    unawaited(_session.writeValue(_deviceKey, '$id').catchError((_) {}));
    _select(d);
  }

  void setHistoryInterval(String iv) {
    if (iv == state.historyInterval) return;
    emit(state.copyWith(historyInterval: iv));
    if (state.selected != null) _onSelection();
  }

  void _select(Device d) {
    emit(state.copyWith(selected: d));
    _onSelection();
  }

  /// Web effect on `[selectedDevice, historyInterval]`.
  Future<void> _onSelection() async {
    final device = state.selected;
    if (device == null) return;
    final gen = ++_selectionGen;
    _reports.useUser(_repo.api.userId);
    _reports.selectDevice(device.id);

    // 0. Drop the previous device's manifest before anything can read it.
    _manifest = (deviceId: null, sensors: const []);
    // 1. Fresh telemetry.
    unawaited(fetchData(device.id));
    // 2. Reset the diagnostics panel.
    _cancelRag();
    _lastWeatherReport = null;
    emit(state.copyWith(
      showDiagnostics: false,
      ragContent: '',
      ragComplete: false,
      ragError: false,
      ragErrorMsg: '',
      ragStreaming: false,
      loadingHistory: true,
      loadingWeather: true,
      weather: null,
    ));

    final interval = state.historyInterval;
    final lat = (device.latitude == null || device.latitude == 0) ? 30.095 : device.latitude!;
    final lon = (device.longitude == null || device.longitude == 0) ? 31.315 : device.longitude!;

    final historyF = _repo.getHistory(device.id, interval: interval);
    final meteoF = _repo.openMeteoCurrent(lat, lon);
    final nomF = _repo.reverseGeocode(lat, lon, arabic: lang == 'ar');

    try {
      final historyRes = await historyF;
      final meteo = await meteoF;
      final nom = await nomF;
      if (isClosed || gen != _selectionGen) return;

      WeatherNow? current;
      final cur = meteo?['current'];
      if (cur is Map) {
        final display = nom?['display_name'];
        current = WeatherNow(
          temperature: cur['temperature_2m'] as num?,
          humidity: cur['relative_humidity_2m'] as num?,
          precipitation: cur['precipitation'] as num?,
          rain: cur['rain'] as num?,
          clouds: cur['cloud_cover'] as num?,
          wind: cur['wind_speed_10m'] as num?,
          solar: cur['shortwave_radiation'] as num?,
          locationName: display is String && display.isNotEmpty ? display.split(',').first : device.location,
        );
      }
      emit(state.copyWith(weather: current, loadingWeather: false));

      // Report: live weather block.
      if (current != null) {
        _lastWeatherReport = {
          'weather_data': {
            'location_name': current.locationName ?? '',
            'latitude': lat,
            'longitude': lon,
            'temperature_c': current.temperature?.toDouble(),
            'relative_humidity_pct': current.humidity?.toDouble(),
            'precipitation_mm': current.precipitation?.toDouble(),
            'rain_mm': current.rain?.toDouble(),
            'cloud_cover_pct': current.clouds?.toDouble(),
            'wind_speed_kmh': current.wind?.toDouble(),
            'solar_radiation_wm2': current.solar?.toDouble(),
            'captured_at': DateTime.now().toUtc().toIso8601String(),
            'source': 'open-meteo',
          },
        };
        recommitWeather();
      }

      if (historyRes != null) {
        var formatted = historyRes;
        if (device.usesWeatherFallback && current != null && formatted.isNotEmpty) {
          final latest = formatted.last;
          if ((latest['temperature'] ?? 0) == 0 && (latest['humidity'] ?? 0) == 0) {
            formatted = [
              ...formatted.take(formatted.length - 1),
              latest.copyWith(
                values: {
                  ...latest.values,
                  'temperature': current.temperature?.toDouble(),
                  'humidity': current.humidity?.toDouble(),
                },
                isWeatherFallback: true,
              ),
            ];
          }
        }
        emit(state.copyWith(history: formatted, loadingHistory: false));

        // Report: historical readings. Use the manifest only if it describes
        // this device.
        final manifestSensors = _manifest.deviceId == device.id ? _manifest.sensors : const <String>[];
        final block = buildIotHistory(formatted, device, interval, manifestSensors);
        if (block != null && (block['points'] as List).isNotEmpty) {
          _reports.record('history', {'iot_history': block});
        }
      } else {
        emit(state.copyWith(history: const [], loadingHistory: false));
      }
    } catch (_) {
      if (isClosed || gen != _selectionGen) return;
      // Web Promise.all rejection: history fails, weather is not applied.
      emit(state.copyWith(loadingHistory: false, loadingWeather: false));
    }
  }

  /// `/weather-charts` responses are also captured by the report store as the
  /// weather block; the web reports the Open-Meteo `current` block, so put it
  /// back after each chart load.
  void recommitWeather() {
    final w = _lastWeatherReport;
    if (w != null) _reports.record('weather', w);
  }

  /// Web `fetchData`: `/iot-status`, then `/devices` again.
  Future<void> fetchData([int? deviceId]) async {
    emit(state.copyWith(loading: true));
    final target = deviceId ?? state.selected?.id ?? 1;
    try {
      final json = await _repo.getStatus(target);
      AppEvents.emit(const RefreshCredits());
      if (isClosed) return;
      emit(state.copyWith(data: json));

      try {
        final devices = await _repo.getDevices();
        if (!isClosed) emit(state.copyWith(devices: devices));
      } catch (_) {}

      // Report: presence rule, uninstalled sensors are omitted entirely.
      final clean = buildIotData(json.sensors);
      final available = clean.keys.toList();
      _manifest = (deviceId: target, sensors: available);
      final dev = state.selected?.id == target ? state.selected : null;
      if (available.isNotEmpty && _reports.selectedDeviceId == target) {
        _reports.record('iot', {
          'iot_data': clean,
          'iot_sensors_available': available,
          'iot_device': {
            'device_id': target,
            'device_name': dev?.name ?? '',
            'installed_location': dev?.location ?? '',
            'latitude': dev?.latitude,
            'longitude': dev?.longitude,
            'mqtt_status': json.mqttStatus ?? 'Unknown',
            'data_source': 'live',
          },
          'iot_ai_status': json.diagnosis?.status ?? 'Unknown',
          'iot_ai_confidence': json.diagnosis?.confidencePercent ?? 0,
        });
      }
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!isClosed) emit(state.copyWith(loading: false));
    } catch (_) {
      if (!isClosed) emit(state.copyWith(loading: false));
    }
  }

  /// 10 s live poll body (`GET /iot/live/{id}`); keeps the last values on error.
  Future<void> pollLive() async {
    final id = state.selected?.id;
    if (id == null || state.isManual) return;
    try {
      final live = await _repo.getLive(id);
      if (isClosed || live == null || state.selected?.id != id) return;
      final prev = state.data;
      if (prev != null) emit(state.copyWith(data: prev.mergeLive(live)));
    } catch (_) {
      // The next tick retries.
    }
  }

  /// "Sync now": `GET /iot/refresh/{id}` then `fetchData`.
  Future<void> syncNow() async {
    final id = state.selected?.id;
    if (id == null) return;
    try {
      await _repo.refresh(id);
      await fetchData(id);
    } catch (_) {}
  }

  void setManual(String key, String value) {
    emit(state.copyWith(manualInputs: {...state.manualInputs, key: value}));
  }

  /// Web `handleManualSubmit`. Returns false on failure (the screen shows
  /// "Failed to submit manual diagnosis").
  Future<bool> submitManual() async {
    emit(state.copyWith(manualLoading: true));
    var ok = true;
    try {
      final m = state.numericManualInputs;
      final res = await _repo.manualDiagnosis({
        'user_id': _repo.api.userId,
        'moisture': m['Soil_Moisture'],
        'ambient_temp': m['Ambient_Temperature'],
        'soil_temp': m['Soil_Temperature'],
        'humidity': m['Humidity'],
        'ph': m['Soil_pH'],
        'nitrogen': m['Nitrogen_Level'],
        'phosphorus': m['Phosphorus_Level'],
        'potassium': m['Potassium_Level'],
        'ec': m['Electrochemical_Signal'],
      });
      AppEvents.emit(const RefreshCredits());
      if (isClosed) return true;
      emit(state.copyWith(manualResult: res));

      final manualData = buildIotData(m);
      final sensors = manualData.keys.toList();
      final dev = state.selected;
      _manifest = (deviceId: dev?.id, sensors: sensors);
      _reports.useUser(_repo.api.userId);
      _reports.record('iot', {
        'iot_data': manualData,
        'iot_sensors_available': sensors,
        'iot_device': {
          'device_id': dev?.id,
          'device_name': dev?.name ?? '',
          'installed_location': dev?.location ?? '',
          'latitude': dev?.latitude,
          'longitude': dev?.longitude,
          'mqtt_status': 'Manual Entry',
          'data_source': 'manual',
        },
        'iot_ai_status': res.status,
        'iot_ai_confidence': res.confidencePercent,
      });
    } catch (_) {
      ok = false;
    }
    if (!isClosed) emit(state.copyWith(manualLoading: false));
    return ok;
  }

  void _cancelRag() {
    _ragGen++;
    _ragSub?.cancel();
    _ragSub = null;
  }

  /// Web `runRAGDiagnosis`: streams `/v1/rag-diagnosis`.
  void runRag(Map<String, dynamic> context) {
    _cancelRag();
    final gen = _ragGen;
    final sensorPayload = state.isManual
        ? state.numericManualInputs
        : Map<String, dynamic>.from(state.data?.sensors ?? const {});
    final weatherPayload = state.weather?.toJson() ?? const <String, dynamic>{};
    final reqLang = lang;

    emit(state.copyWith(
      ragContent: '',
      ragThinking: '',
      ragIsThinking: false,
      ragStreaming: true,
      ragComplete: false,
      ragError: false,
      ragErrorMsg: '',
      showDiagnostics: true,
    ));

    final full = StringBuffer();
    _ragSub = _repo.api
        .streamSse('/v1/rag-diagnosis', body: {
          'sensor_data': sensorPayload,
          'weather_data': weatherPayload,
          'context': context,
          'data_source': state.isManual ? 'manual' : 'live',
          'lang': reqLang,
        })
        .listen(
          (ev) {
            if (isClosed || gen != _ragGen) return;
            if (ev.error != null) {
              emit(state.copyWith(ragError: true, ragErrorMsg: ev.error));
              return;
            }
            final reasoning = ev.reasoning;
            if (reasoning != null && reasoning.isNotEmpty) {
              emit(state.copyWith(ragIsThinking: true, ragThinking: state.ragThinking + reasoning));
              return;
            }
            final content = ev.content;
            if (content != null && content.isNotEmpty) {
              full.write(content);
              emit(state.copyWith(ragIsThinking: false, ragContent: state.ragContent + content));
            }
          },
          onError: (Object e) {
            if (isClosed || gen != _ragGen) return;
            emit(state.copyWith(
              ragError: true,
              ragErrorMsg: e is AppException ? e.message : '$e',
              ragStreaming: false,
            ));
            _ragSub = null;
          },
          onDone: () {
            if (isClosed || gen != _ragGen) return;
            emit(state.copyWith(ragComplete: true, ragStreaming: false, ragIsThinking: false));
            _reports.record('iot', {'iot_rag_text': full.toString()}, lang: reqLang);
            _ragSub = null;
          },
          cancelOnError: true,
        );
  }

  /// "New analysis": hide and clear the panel.
  void newAnalysis() {
    _cancelRag();
    emit(state.copyWith(
      showDiagnostics: false,
      ragContent: '',
      ragThinking: '',
      ragComplete: false,
      ragStreaming: false,
    ));
  }

  /// Language switched: re-translate a finished answer (web L288-304).
  Future<void> setLang(String newLang) async {
    if (newLang == lang) return;
    lang = newLang;
    if (state.ragContent.isNotEmpty && state.ragComplete && !state.ragStreaming) {
      final gen = _ragGen;
      emit(state.copyWith(ragStreaming: true));
      final translated = await TextTranslator.translate(state.ragContent, newLang);
      if (isClosed || gen != _ragGen) return;
      emit(state.copyWith(ragContent: translated, ragStreaming: false));
    }
  }

  @override
  Future<void> close() {
    _cancelRag();
    return super.close();
  }
}
