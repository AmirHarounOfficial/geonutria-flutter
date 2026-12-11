import 'dart:async';
import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../localization/app_lang.dart';
import '../network/api_client.dart';
import '../network/app_events.dart';
import '../storage/secure_session.dart';

/// Keys of the farm context (web `GlobalContextBar` EMPTY).
const contextKeys = [
  'cropType', 'cropVariety', 'location', 'season',
  'irrigationType', 'waterQuantity', 'soilType', 'analysisDepth',
];

/// Saved per farm on the server (`FARM_KEYS`).
const farmContextKeys = [
  'cropType', 'cropVariety', 'location', 'irrigationType', 'waterQuantity', 'soilType',
];

/// m³ / feddan / week, applied when the irrigation type changes.
const waterBaselines = {'drip': 25, 'sprinkler': 35, 'flood': 50, 'pivot': 30};

/// Bilingual option lists: `GET /context/options` (public), falling back to
/// the bundled copy of the server's `data/context_options.json`.
class ContextOptions {
  ContextOptions._(this._raw);
  final Map<String, dynamic> _raw;

  static ContextOptions? _cached;
  static Future<ContextOptions>? _loading;

  static Future<ContextOptions> load(ApiClient api) {
    if (_cached != null) return Future.value(_cached);
    return _loading ??= () async {
      Map<String, dynamic>? raw;
      try {
        final res = await api.get('/context/options');
        if (res is Map && res['en'] is Map) raw = Map<String, dynamic>.from(res);
      } catch (_) {}
      if (raw == null) {
        try {
          raw = Map<String, dynamic>.from(
            jsonDecode(await rootBundle.loadString('assets/data/context_options.json')) as Map,
          );
        } catch (_) {
          raw = {'en': {}, 'ar': {}};
        }
      }
      _loading = null;
      return _cached = ContextOptions._(raw);
    }();
  }

  Map<String, dynamic> _lang([String? lang]) {
    final l = lang ?? AppLang.current;
    final m = _raw[l == 'en' ? 'en' : 'ar'];
    return m is Map ? Map<String, dynamic>.from(m) : const {};
  }

  /// key → label for a group (`crops`, `locations`, `seasons`,
  /// `irrigationTypes`, `soilTypes`, `analysisDepthOptions`).
  Map<String, String> group(String name, [String? lang]) {
    final g = _lang(lang)[name];
    if (g is! Map) return const {};
    return {for (final e in g.entries) '${e.key}': '${e.value}'};
  }

  Map<String, String> varieties(String? crop, [String? lang]) {
    if (crop == null || crop.isEmpty) return const {};
    final v = _lang(lang)['varieties'];
    if (v is! Map) return const {};
    final c = v[crop];
    if (c is! Map) return const {};
    return {for (final e in c.entries) '${e.key}': '${e.value}'};
  }

  /// Label for a stored value, or the value itself (custom entries).
  String label(String group, String? key, [String? lang]) {
    if (key == null || key.isEmpty) return '';
    return this.group(group, lang)[key] ?? key;
  }

  String varietyLabel(String? crop, String? key, [String? lang]) {
    if (key == null || key.isEmpty) return '';
    return varieties(crop, lang)[key] ?? key;
  }
}

class FarmContextState extends Equatable {
  const FarmContextState({
    this.values = const {},
    this.activeFarmId,
    this.loaded = false,
    this.summary = '',
    this.farms = const [],
    this.defaultFarmId,
  });

  /// cropType, cropVariety, location, season, irrigationType, waterQuantity,
  /// soilType, analysisDepth — all strings ('' = not set).
  final Map<String, String> values;
  final int? activeFarmId;
  final bool loaded;
  final String summary;
  final List<Map<String, dynamic>> farms;
  final int? defaultFarmId;

  String v(String key) => values[key] ?? '';
  int get filledCount => contextKeys.where((k) => v(k).isNotEmpty).length;

  /// Body sent to AI endpoints as `context` (non-empty values only).
  Map<String, dynamic> get asRequestContext => {
    for (final k in contextKeys)
      if (v(k).isNotEmpty) k: k == 'waterQuantity' ? (double.tryParse(v(k)) ?? v(k)) : v(k),
  };

  FarmContextState copyWith({
    Map<String, String>? values,
    int? activeFarmId,
    bool clearFarm = false,
    bool? loaded,
    String? summary,
    List<Map<String, dynamic>>? farms,
    int? defaultFarmId,
  }) => FarmContextState(
    values: values ?? this.values,
    activeFarmId: clearFarm ? null : (activeFarmId ?? this.activeFarmId),
    loaded: loaded ?? this.loaded,
    summary: summary ?? this.summary,
    farms: farms ?? this.farms,
    defaultFarmId: defaultFarmId ?? this.defaultFarmId,
  );

  @override
  List<Object?> get props => [values, activeFarmId, loaded, summary, farms, defaultFarmId];
}

/// Shared farm context + active farm (web `activeFarm.js` + GlobalContextBar).
/// Provided once at the shell so every screen reads the same values.
class FarmContextCubit extends Cubit<FarmContextState> {
  FarmContextCubit(this._api, this._session) : super(const FarmContextState()) {
    _subs.add(AppEvents.on<ContextChanged>((e) {
      if (e.source != _instanceId) reload();
    }));
    _subs.add(AppEvents.on<FarmsChanged>((_) => reload()));
  }

  final ApiClient _api;
  final SecureSession _session;
  final String _instanceId = 'ctx-${DateTime.now().microsecondsSinceEpoch}';
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _debounce;
  Map<String, String> _lastSaved = const {};

  static const _localKey = 'geonutria_global_context';
  String get _farmKey => 'gn_active_farm_${_api.userId ?? 'anon'}';

  /// Boot: local copy first (instant), then active farm, then server.
  Future<void> init({int? defaultFarmId}) async {
    try {
      final raw = await _session.readValue(_localKey);
      if (raw != null) {
        final m = jsonDecode(raw);
        if (m is Map) {
          emit(state.copyWith(values: {for (final k in contextKeys) k: '${m[k] ?? ''}'}));
        }
      }
    } catch (_) {}
    int? farm;
    try {
      farm = int.tryParse(await _session.readValue(_farmKey) ?? '');
    } catch (_) {}
    emit(state.copyWith(activeFarmId: farm ?? defaultFarmId, defaultFarmId: defaultFarmId));
    await reload();
  }

  /// `GET /context/me?lang=..[&farm_id=..]`.
  Future<void> reload() async {
    try {
      final res = await _api.get('/context/me', query: {
        'lang': AppLang.isAr ? 'ar' : 'en',
        if (state.activeFarmId != null) 'farm_id': state.activeFarmId,
      });
      if (res is! Map) return;
      final eff = res['effective'] is Map ? Map<String, dynamic>.from(res['effective']) : <String, dynamic>{};
      final values = <String, String>{
        for (final k in contextKeys) k: eff[k] == null ? '' : _fmt(eff[k]),
      };
      _lastSaved = Map.of(values);
      final farms = (res['farms'] is List)
          ? (res['farms'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      final defaultFarm = (res['default_farm_id'] as num?)?.toInt();
      // Active farm pick order: previous if still valid, saved, default, first.
      int? active = state.activeFarmId;
      if (active != null && farms.isNotEmpty && !farms.any((f) => f['id'] == active)) active = null;
      active ??= defaultFarm ?? (eff['farm_id'] as num?)?.toInt() ??
          (farms.isNotEmpty ? (farms.first['id'] as num?)?.toInt() : null);
      emit(state.copyWith(
        values: values,
        loaded: true,
        summary: '${res['summary'] ?? ''}',
        farms: farms,
        defaultFarmId: defaultFarm,
        activeFarmId: active,
      ));
      _persistLocal();
    } catch (_) {
      emit(state.copyWith(loaded: true));
    }
  }

  static String _fmt(dynamic v) {
    if (v is double && v == v.roundToDouble()) return v.toInt().toString();
    return '$v';
  }

  /// `publishActiveFarmId`.
  Future<void> setActiveFarm(int? farmId) async {
    if (farmId == state.activeFarmId) return;
    emit(farmId == null ? state.copyWith(clearFarm: true) : state.copyWith(activeFarmId: farmId));
    await _session.writeValue(_farmKey, farmId?.toString());
    AppEvents.emit(ActiveFarmChanged(farmId));
    await reload();
  }

  /// Update one field with the web rules (crop clears variety; irrigation
  /// fills the water baseline), then save after 700 ms.
  void setValue(String key, String value) {
    final next = Map<String, String>.from(state.values);
    next[key] = value;
    if (key == 'cropType' && value != state.v('cropType')) next['cropVariety'] = '';
    if (key == 'irrigationType' && waterBaselines.containsKey(value)) {
      next['waterQuantity'] = '${waterBaselines[value]}';
    }
    emit(state.copyWith(values: next));
    _persistLocal();
    if (!state.loaded) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), _save);
  }

  void clearValue(String key) => setValue(key, '');

  Future<void> _save() async {
    final cur = state.values;
    final jobs = <Future<dynamic>>[];
    final farmChanged = farmContextKeys.any((k) => (cur[k] ?? '') != (_lastSaved[k] ?? ''));
    if (farmChanged && state.activeFarmId != null) {
      jobs.add(_api.put('/context/farm/${state.activeFarmId}', body: {
        'context': {
          for (final k in farmContextKeys)
            if ((cur[k] ?? '').isNotEmpty)
              k: k == 'waterQuantity' ? (double.tryParse(cur[k]!) ?? cur[k]) : cur[k],
        },
      }));
    }
    if ((cur['analysisDepth'] ?? '') != (_lastSaved['analysisDepth'] ?? '')) {
      final d = cur['analysisDepth'] ?? '';
      jobs.add(_api.put('/context/prefs', body: {'analysisDepth': d.isEmpty ? 'standard' : d}));
    }
    if ((cur['season'] ?? '') != (_lastSaved['season'] ?? '')) {
      final s = cur['season'] ?? '';
      jobs.add(_api.put('/context/prefs',
          body: s.isEmpty ? {'seasonMode': 'auto'} : {'seasonMode': 'manual', 'season': s}));
    }
    if (jobs.isEmpty) return;
    try {
      await Future.wait(jobs);
      _lastSaved = Map.of(cur);
      AppEvents.emit(ContextChanged(source: _instanceId));
    } catch (_) {
      // Keep local values; the next change retries.
    }
  }

  /// "Make default" (`PUT /context/prefs {default_farm_id}`).
  Future<void> setDefaultFarm(int farmId) async {
    await _api.put('/context/prefs', body: {'default_farm_id': farmId});
    emit(state.copyWith(defaultFarmId: farmId));
    AppEvents.emit(ContextChanged(source: _instanceId));
  }

  void _persistLocal() {
    _session.writeValue(_localKey, jsonEncode(state.values)).catchError((_) {});
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    return super.close();
  }
}
