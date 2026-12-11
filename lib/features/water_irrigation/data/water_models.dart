import 'package:equatable/equatable.dart';

double? _d(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

/// Formats a number the way JavaScript's `String(n)` does for the values the
/// web shows (`12` for 12.0, `12.5` for 12.5).
String jsNum(num? v) {
  if (v == null) return '';
  if (v is int) return '$v';
  if (v.isNaN || v.isInfinite) return '$v';
  if (v == v.truncateToDouble() && v.abs() < 1e15) return v.toInt().toString();
  return v.toString();
}

/// `farm.weather` from `GET /water/context` (today's Open-Meteo values).
class WaterWeather extends Equatable {
  const WaterWeather({this.tMin, this.tMax, this.tMean, this.rainfall, this.windSpeed, this.rhMean});

  factory WaterWeather.fromJson(Map<String, dynamic> j) => WaterWeather(
        tMin: _d(j['t_min']),
        tMax: _d(j['t_max']),
        tMean: _d(j['t_mean']),
        rainfall: _d(j['rainfall']),
        windSpeed: _d(j['wind_speed']),
        rhMean: _d(j['rh_mean']),
      );

  final double? tMin, tMax, tMean, rainfall, windSpeed, rhMean;

  @override
  List<Object?> get props => [tMin, tMax, tMean, rainfall, windSpeed, rhMean];
}

class WaterDevice extends Equatable {
  const WaterDevice({required this.id, required this.name, this.latitude, this.longitude, this.soilEc, this.soilMoisture});

  factory WaterDevice.fromJson(Map<String, dynamic> j) {
    final r = j['readings'] is Map ? Map<String, dynamic>.from(j['readings'] as Map) : const <String, dynamic>{};
    return WaterDevice(
      id: '${j['id']}',
      name: '${j['name'] ?? ''}',
      latitude: _d(j['latitude']),
      longitude: _d(j['longitude']),
      soilEc: _d(r['soil_ec']),
      soilMoisture: _d(r['soil_moisture']),
    );
  }

  final String id;
  final String name;
  final double? latitude, longitude, soilEc, soilMoisture;

  /// Web: `d.latitude && d.longitude` (0 counts as missing).
  bool get located => (latitude ?? 0) != 0 && (longitude ?? 0) != 0;

  @override
  List<Object?> get props => [id, name, latitude, longitude, soilEc, soilMoisture];
}

class WaterCrop extends Equatable {
  const WaterCrop({required this.id, required this.name, this.estimatedKc});

  factory WaterCrop.fromJson(Map<String, dynamic> j) =>
      WaterCrop(id: '${j['id']}', name: '${j['name'] ?? ''}', estimatedKc: _d(j['estimated_kc']));

  final String id;
  final String name;
  final double? estimatedKc;

  @override
  List<Object?> get props => [id, name, estimatedKc];
}

class WaterFarm extends Equatable {
  const WaterFarm({required this.id, required this.name, this.weather, this.devices = const [], this.crops = const []});

  factory WaterFarm.fromJson(Map<String, dynamic> j) => WaterFarm(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        weather: j['weather'] is Map ? WaterWeather.fromJson(Map<String, dynamic>.from(j['weather'] as Map)) : null,
        devices: (j['devices'] is List)
            ? (j['devices'] as List).whereType<Map>().map((e) => WaterDevice.fromJson(Map<String, dynamic>.from(e))).toList()
            : const [],
        crops: (j['crops'] is List)
            ? (j['crops'] as List).whereType<Map>().map((e) => WaterCrop.fromJson(Map<String, dynamic>.from(e))).toList()
            : const [],
      );

  final String id;
  final String name;
  final WaterWeather? weather;
  final List<WaterDevice> devices;
  final List<WaterCrop> crops;

  @override
  List<Object?> get props => [id, name, weather, devices, crops];
}

/// Response of `POST /water/calculate` (`IrrigationResponse`).
class WaterResult extends Equatable {
  const WaterResult({
    required this.totalLitersPerHectare,
    required this.etoMmDay,
    required this.etcMmDay,
    required this.leachingFraction,
    required this.optimalTime,
    required this.optimalTimeI18n,
    required this.recommendation,
    required this.recommendationI18n,
  });

  factory WaterResult.fromJson(Map<String, dynamic> j) {
    Map<String, String> i18n(dynamic v) =>
        v is Map ? v.map((k, val) => MapEntry('$k', '${val ?? ''}')) : const <String, String>{};
    return WaterResult(
      totalLitersPerHectare: _d(j['total_water_required_liters_per_hectare']) ?? 0,
      etoMmDay: _d(j['eto_mm_day']) ?? 0,
      etcMmDay: _d(j['etc_mm_day']) ?? 0,
      leachingFraction: _d(j['leaching_requirement_fraction']) ?? 0,
      optimalTime: '${j['optimal_time'] ?? ''}',
      optimalTimeI18n: i18n(j['optimal_time_i18n']),
      recommendation: '${j['recommendation'] ?? ''}',
      recommendationI18n: i18n(j['recommendation_i18n']),
    );
  }

  final double totalLitersPerHectare;
  final double etoMmDay;
  final double etcMmDay;
  final double leachingFraction;
  final String optimalTime;
  final Map<String, String> optimalTimeI18n;
  final String recommendation;
  final Map<String, String> recommendationI18n;

  /// `Math.round(total_L_per_ha × 0.42)` — liters per faddan.
  int get litersPerFaddan => (totalLitersPerHectare * 0.42).round();

  String optimalTimeFor(String lang) {
    final v = optimalTimeI18n[lang];
    return (v != null && v.isNotEmpty) ? v : optimalTime;
  }

  String recommendationFor(String lang) {
    final v = recommendationI18n[lang];
    return (v != null && v.isNotEmpty) ? v : recommendation;
  }

  @override
  List<Object?> get props => [totalLitersPerHectare, etoMmDay, etcMmDay, leachingFraction, optimalTime, recommendation];
}

/// One day of the 5-day forecast comparison (web `forecastResults[]`).
class ForecastDayResult extends Equatable {
  const ForecastDayResult({required this.date, required this.result, required this.windSpeed, required this.rainfall, required this.score});

  final String date;
  final WaterResult result;
  final double windSpeed;
  final double rainfall;
  final double score;

  @override
  List<Object?> get props => [date, result, windSpeed, rainfall, score];
}

/// Open-Meteo `daily` block.
class OpenMeteoDaily extends Equatable {
  const OpenMeteoDaily({
    required this.time,
    required this.tMax,
    required this.tMin,
    required this.tMean,
    required this.precipitation,
    required this.windMax,
  });

  static OpenMeteoDaily? fromJson(dynamic j) {
    if (j is! Map) return null;
    List<double?> nums(dynamic v) => v is List ? v.map(_d).toList() : const [];
    return OpenMeteoDaily(
      time: j['time'] is List ? (j['time'] as List).map((e) => '$e').toList() : const [],
      tMax: nums(j['temperature_2m_max']),
      tMin: nums(j['temperature_2m_min']),
      tMean: nums(j['temperature_2m_mean']),
      precipitation: nums(j['precipitation_sum']),
      windMax: nums(j['windspeed_10m_max']),
    );
  }

  final List<String> time;
  final List<double?> tMax, tMin, tMean, precipitation, windMax;

  double? at(List<double?> list, int i) => i < list.length ? list[i] : null;

  @override
  List<Object?> get props => [time, tMax, tMin, tMean, precipitation, windMax];
}

/// FAO crop table (web `cropDatabase`).
class FaoCrop {
  const FaoCrop(this.id, this.nameAr, this.nameEn, this.kc, this.toleranceEc);
  final String id;
  final String nameAr;
  final String nameEn;
  final double kc;
  final double toleranceEc;
}

const List<FaoCrop> faoCrops = [
  FaoCrop('tomato', 'طماطم', 'Tomato', 1.15, 2.5),
  FaoCrop('potato', 'بطاطس', 'Potato', 1.15, 1.7),
  FaoCrop('wheat', 'قمح', 'Wheat', 1.15, 6.0),
  FaoCrop('corn', 'ذرة', 'Corn', 1.20, 1.7),
  FaoCrop('olive', 'زيتون', 'Olive', 0.70, 5.0),
  FaoCrop('date_palm', 'نخيل البلح', 'Date Palm', 0.95, 4.0),
  FaoCrop('citrus', 'موالح', 'Citrus', 0.75, 1.7),
  FaoCrop('grapes', 'عنب', 'Grapes', 0.85, 1.5),
  FaoCrop('mango', 'مانجو', 'Mango', 0.80, 2.0),
  FaoCrop('onion', 'بصل', 'Onion', 1.05, 1.2),
  FaoCrop('alfalfa', 'برسيم حجازي', 'Alfalfa', 1.05, 2.0),
];

/// Form defaults (web `formData` initial state), all strings.
const Map<String, String> waterFormDefaults = {
  't_min': '',
  't_max': '',
  't_mean': '',
  'rh_mean': '50',
  'wind_speed': '',
  'rainfall': '',
  'crop_type': 'طماطم',
  'kc': '0.8',
  'soil_type': 'رملية',
  'irrigation_efficiency': '0.9',
  'water_ec': '1.0',
  'soil_ec': '2.0',
  'crop_tolerance_ec': '3.0',
  'soil_moisture': '',
};
