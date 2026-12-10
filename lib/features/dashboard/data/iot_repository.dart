import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import 'iot_models.dart';
import 'sensor_defs.dart';

/// IoT endpoints used by the dashboard (web `IoTView.js`), plus the two
/// external look-ups (Open-Meteo, Nominatim).
class IotRepository {
  IotRepository(this._api);

  final ApiClient _api;

  ApiClient get api => _api;

  /// External calls are capped at 6 s (web `fetchJson(url, 6000)`).
  static final Dio _external = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
      sendTimeout: const Duration(seconds: 6),
      headers: {'User-Agent': 'GeoNutria-Mobile'},
    ),
  );

  /// `GET /devices?user_id=`.
  Future<List<Device>> getDevices() async {
    final data = await _api.get('/devices', query: _api.authQuery());
    if (data is List) {
      return [
        for (final e in data.whereType<Map>()) Device.fromJson(Map<String, dynamic>.from(e)),
      ];
    }
    return const [];
  }

  /// `GET /iot-status?user_id=&device_id=`.
  Future<IotSnapshot> getStatus(int deviceId) async {
    final data = await _api.get('/iot-status', query: _api.authQuery({'device_id': deviceId}));
    return IotSnapshot.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// `GET /iot/live/{id}`: free snapshot used by the 10 s poll.
  Future<Map<String, dynamic>?> getLive(int deviceId) async {
    final data = await _api.get('/iot/live/$deviceId');
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  /// `GET /iot/refresh/{id}` ("Sync now").
  Future<void> refresh(int deviceId) => _api.get('/iot/refresh/$deviceId');

  /// `GET /iot-history/{id}?limit=&interval=`, returned oldest → newest with
  /// `ec / 1000` rounded to 2 decimals (web `processedData`). Null when the
  /// response is not `{status: 'success', data}`.
  Future<List<HistoryRow>?> getHistory(int deviceId, {required String interval}) async {
    final limit = interval == 'Hours' ? 48 : 50;
    final data = await _api.get(
      '/iot-history/$deviceId',
      query: _api.authQuery({'limit': limit, 'interval': interval}),
    );
    if (data is! Map || data['status'] != 'success' || data['data'] is! List) return null;
    final rows = (data['data'] as List).whereType<Map>().toList().reversed;
    return [
      for (final r in rows)
        HistoryRow(
          timestamp: '${r['timestamp'] ?? ''}',
          values: {
            for (final s in allSensors)
              s.historyKey: () {
                final v = toD(r[s.historyKey]);
                if (v == null || s.divideBy == null) return v;
                return round2(v / s.divideBy!);
              }(),
          },
        ),
    ];
  }

  /// `POST /manual-diagnosis` → `ai_diagnosis`.
  Future<Diagnosis> manualDiagnosis(Map<String, dynamic> body) async {
    final data = await _api.post('/manual-diagnosis', body: body);
    final map = data is Map ? data : const {};
    return Diagnosis.fromJson(map['ai_diagnosis'] is Map ? Map<String, dynamic>.from(map['ai_diagnosis'] as Map) : null);
  }

  /// `GET /weather-charts/{id}?interval=`. Null when the server did not
  /// answer `{status: 'success', data: [...]}`.
  Future<List<WeatherPoint>?> getWeatherCharts(int deviceId, {required String interval}) async {
    final data = await _api.get('/weather-charts/$deviceId', query: _api.authQuery({'interval': interval}));
    if (data is! Map || data['status'] != 'success' || data['data'] is! List) return null;
    return [
      for (final e in (data['data'] as List).whereType<Map>()) WeatherPoint.fromJson(Map<String, dynamic>.from(e)),
    ];
  }

  /// Open-Meteo `current` block; null on any failure.
  Future<Map<String, dynamic>?> openMeteoCurrent(double lat, double lon) => _json(
    'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon'
    '&current=temperature_2m,relative_humidity_2m,precipitation,rain,cloud_cover,wind_speed_10m,shortwave_radiation',
  );

  /// Nominatim reverse geocode; null on any failure.
  Future<Map<String, dynamic>?> reverseGeocode(double lat, double lon, {required bool arabic}) => _json(
    'https://nominatim.openstreetmap.org/reverse?format=json&accept-language=${arabic ? 'ar' : 'en'}&lat=$lat&lon=$lon',
  );

  Future<Map<String, dynamic>?> _json(String url) async {
    try {
      final res = await _external.get<dynamic>(url);
      final d = res.data;
      return d is Map ? Map<String, dynamic>.from(d) : null;
    } catch (_) {
      return null;
    }
  }
}
