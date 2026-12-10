import 'dart:convert';

import 'package:equatable/equatable.dart';

/// An IoT device from `GET /devices?user_id=` (web `devices[]`).
class Device extends Equatable {
  const Device({
    required this.id,
    required this.name,
    this.location,
    this.latitude,
    this.longitude,
    this.mqttTopics = const [],
  });

  final int id;

  /// `device_name` (may be empty, like the web).
  final String name;

  /// `installed_location`.
  final String? location;
  final double? latitude;
  final double? longitude;

  /// `mqtt_topics` (a JSON string or an array on the wire).
  final List<String> mqttTopics;

  bool get hasLocation => latitude != null && longitude != null;

  /// Web: `topics.includes("WEATHER_API_FALLBACK")`.
  bool get usesWeatherFallback => mqttTopics.contains('WEATHER_API_FALLBACK');

  factory Device.fromJson(Map<String, dynamic> j) => Device(
    id: toInt(j['id']) ?? 0,
    name: (j['device_name'] ?? '').toString(),
    location: j['installed_location']?.toString(),
    latitude: toD(j['latitude']),
    longitude: toD(j['longitude']),
    mqttTopics: _topics(j['mqtt_topics']),
  );

  static List<String> _topics(dynamic raw) {
    try {
      final v = raw is String ? jsonDecode(raw) : raw;
      if (v is List) return [for (final t in v) '$t'];
    } catch (_) {
      // Malformed topics: the web swallows the parse error too.
    }
    return const [];
  }

  @override
  List<Object?> get props => [id, name, location, latitude, longitude, mqttTopics];
}

/// `ai_diagnosis` block shared by `/iot-status` and `/manual-diagnosis`.
class Diagnosis extends Equatable {
  const Diagnosis({required this.status, required this.probabilities});

  /// Healthy / Moderate Stress / High Stress / No Live Data / Unknown.
  final String status;

  /// Keyed Healthy / Moderate / High.
  final Map<String, double> probabilities;

  factory Diagnosis.fromJson(Map<String, dynamic>? j) => Diagnosis(
    status: (j?['status'] ?? 'Unknown').toString(),
    probabilities: _toDoubleMap(j?['probabilities']),
  );

  /// Web `readConfidence`: status is mapped to the probabilities key.
  int get confidencePercent {
    const probKey = {'Healthy': 'Healthy', 'Moderate Stress': 'Moderate', 'High Stress': 'High'};
    final raw = probabilities[probKey[status]] ?? 0;
    final pct = (raw * 100).round();
    return pct;
  }

  @override
  List<Object?> get props => [status, probabilities];
}

/// Live telemetry (`/iot-status`, merged with `/iot/live/{id}` polls).
class IotSnapshot extends Equatable {
  const IotSnapshot({
    required this.sensors,
    this.visibleKeys,
    this.lastSeenSeconds,
    this.mqttStatus,
    this.diagnosis,
    this.dashboardUrl,
  });

  /// Raw `sensors` map. A value may be null (kept, like the web, so the
  /// sensor payload sent to the AI matches `{...data.sensors}`).
  final Map<String, dynamic> sensors;

  /// `visible_keys`; null when the server did not send it.
  final List<String>? visibleKeys;
  final int? lastSeenSeconds;
  final String? mqttStatus;
  final Diagnosis? diagnosis;
  final String? dashboardUrl;

  factory IotSnapshot.fromJson(Map<String, dynamic> j) => IotSnapshot(
    sensors: j['sensors'] is Map ? Map<String, dynamic>.from(j['sensors'] as Map) : const {},
    visibleKeys: j['visible_keys'] is List ? [for (final k in j['visible_keys'] as List) '$k'] : null,
    lastSeenSeconds: toInt(j['last_seen_seconds']),
    mqttStatus: j['mqtt_status']?.toString(),
    diagnosis: j['ai_diagnosis'] is Map
        ? Diagnosis.fromJson(Map<String, dynamic>.from(j['ai_diagnosis'] as Map))
        : null,
    dashboardUrl: j['dashboard_url']?.toString(),
  );

  /// Web live-poll merge: `sensors: live.sensors || prev.sensors`,
  /// `visible_keys`/`last_seen_seconds` replaced, `mqtt_status || prev`.
  IotSnapshot mergeLive(Map<String, dynamic> live) => IotSnapshot(
    sensors: live['sensors'] is Map ? Map<String, dynamic>.from(live['sensors'] as Map) : sensors,
    visibleKeys: live['visible_keys'] is List ? [for (final k in live['visible_keys'] as List) '$k'] : null,
    lastSeenSeconds: toInt(live['last_seen_seconds']),
    mqttStatus: (live['mqtt_status']?.toString().isNotEmpty ?? false) ? live['mqtt_status'].toString() : mqttStatus,
    diagnosis: diagnosis,
    dashboardUrl: dashboardUrl,
  );

  @override
  List<Object?> get props => [sensors, visibleKeys, lastSeenSeconds, mqttStatus, diagnosis];
}

/// One row of `/iot-history/{id}`, chronological, with `ec` already divided
/// by 1000 (web `processedData`).
class HistoryRow extends Equatable {
  const HistoryRow({required this.timestamp, required this.values, this.isWeatherFallback = false});

  final String timestamp;

  /// historyKey → value (null when the server sent null).
  final Map<String, double?> values;
  final bool isWeatherFallback;

  double? operator [](String key) => values[key];

  HistoryRow copyWith({Map<String, double?>? values, bool? isWeatherFallback}) => HistoryRow(
    timestamp: timestamp,
    values: values ?? this.values,
    isWeatherFallback: isWeatherFallback ?? this.isWeatherFallback,
  );

  @override
  List<Object?> get props => [timestamp, values, isWeatherFallback];
}

/// Open-Meteo `current` block + Nominatim place name (web `weatherData`).
class WeatherNow extends Equatable {
  const WeatherNow({
    this.temperature,
    this.humidity,
    this.precipitation,
    this.rain,
    this.clouds,
    this.wind,
    this.solar,
    this.locationName,
  });

  final num? temperature;
  final num? humidity;
  final num? precipitation;
  final num? rain;
  final num? clouds;
  final num? wind;
  final num? solar;
  final String? locationName;

  /// Body sent as `weather_data` to `/v1/rag-diagnosis` (same keys as the web).
  Map<String, dynamic> toJson() => {
    'temperature': temperature,
    'humidity': humidity,
    'precipitation': precipitation,
    'rain': rain,
    'clouds': clouds,
    'wind': wind,
    'solar': solar,
    'locationName': locationName,
  };

  @override
  List<Object?> get props => [temperature, humidity, precipitation, rain, clouds, wind, solar, locationName];
}

/// A point of `GET /weather-charts/{id}`.
class WeatherPoint extends Equatable {
  const WeatherPoint({required this.label, required this.isForecast, this.source, required this.values});

  final String label;
  final bool isForecast;

  /// 'db' | 'api'.
  final String? source;

  /// temperature_c, relative_humidity, precipitation_mm, cloud_cover_pct,
  /// wind_speed_kmh, solar_radiation_wm2.
  final Map<String, double?> values;

  static const keys = [
    'temperature_c',
    'relative_humidity',
    'precipitation_mm',
    'cloud_cover_pct',
    'wind_speed_kmh',
    'solar_radiation_wm2',
  ];

  factory WeatherPoint.fromJson(Map<String, dynamic> j) => WeatherPoint(
    label: (j['label'] ?? '').toString(),
    isForecast: j['is_forecast'] == true,
    source: j['source']?.toString(),
    values: {for (final k in keys) k: toD(j[k])},
  );

  @override
  List<Object?> get props => [label, isForecast, source, values];
}

int? toInt(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse('$v') ?? double.tryParse('$v')?.toInt();
}

double? toD(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String && v.trim().isEmpty) return null;
  return double.tryParse('$v');
}

Map<String, double> _toDoubleMap(dynamic v) {
  if (v is! Map) return {};
  final out = <String, double>{};
  v.forEach((k, val) {
    final d = toD(val);
    if (d != null) out['$k'] = d;
  });
  return out;
}
