import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import 'water_models.dart';

/// Endpoints used by the web `WaterIrrigationView`:
/// `GET /water/context?user_id`, `POST /water/calculate`, plus the public
/// Open-Meteo forecast (no auth, called directly as the web does).
class WaterRepository {
  WaterRepository(this._api, {Dio? external}) : _external = external ?? Dio();

  final ApiClient _api;
  final Dio _external;

  Future<List<WaterFarm>> context(int userId) async {
    final data = await _api.get('/water/context', query: {'user_id': userId});
    final farms = data is Map ? data['farms'] : null;
    if (farms is! List) return const [];
    return farms.whereType<Map>().map((e) => WaterFarm.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<WaterResult> calculate(Map<String, dynamic> payload) async {
    final data = await _api.post('/water/calculate', body: payload);
    return WaterResult.fromJson(data is Map ? Map<String, dynamic>.from(data) : const {});
  }

  /// `https://api.open-meteo.com/v1/forecast?...&timezone=auto`; returns the
  /// `daily` block or null when the response has none.
  Future<OpenMeteoDaily?> forecast(double lat, double lng) async {
    final res = await _external.get<dynamic>(
      'https://api.open-meteo.com/v1/forecast',
      queryParameters: {
        'latitude': jsNum(lat),
        'longitude': jsNum(lng),
        'daily': 'temperature_2m_max,temperature_2m_min,temperature_2m_mean,precipitation_sum,windspeed_10m_max',
        'timezone': 'auto',
      },
    );
    final data = res.data;
    if (data is Map && data['daily'] != null) return OpenMeteoDaily.fromJson(data['daily']);
    return null;
  }
}
