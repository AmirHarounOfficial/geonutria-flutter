import 'iot_models.dart';

/// Colour logic of a sensor (web `colorConfig.logic`).
enum ColorLogic { bellCurve, linearLowToHigh, linearHighToLow }

/// Status colour bucket (web `text-red-500` / `text-yellow-500` /
/// `text-emerald-500`, grey when there is no number).
enum ValueTone { red, yellow, green, grey }

/// One of the 12 sensors of `IoTView.js` `ALL_SENSORS` (L889-1014).
class SensorDef {
  const SensorDef({
    required this.key,
    required this.historyKey,
    required this.labelKey,
    required this.unitKey,
    required this.logic,
    required this.ranges,
    required this.defaultManual,
    this.divideBy,
    this.unitFallback = '',
  });

  /// Wire key in `sensors` (e.g. `Soil_Moisture`).
  final String key;

  /// Column in `/iot-history` rows.
  final String historyKey;

  /// `t.dashboard.<labelKey>`.
  final String labelKey;

  /// `t.common.units.<unitKey>` ('' = no unit).
  final String unitKey;
  final String unitFallback;
  final ColorLogic logic;

  /// bellCurve: redLow, yellowLow, green, yellowHigh, redHigh.
  /// linear*: red, yellow, green.
  final Map<String, double> ranges;

  /// Manual-mode default (web `manualInputs`).
  final double defaultManual;
  final double? divideBy;

  /// Gauge maximum (web `normalizeValue`).
  double get gaugeMax => switch (logic) {
    ColorLogic.linearLowToHigh => ranges['green']!,
    ColorLogic.linearHighToLow => ranges['red']!,
    ColorLogic.bellCurve => ranges['redHigh']!,
  };

  /// Web `getColorClass`.
  ValueTone toneFor(double? v) {
    if (v == null || v.isNaN) return ValueTone.grey;
    final r = ranges;
    switch (logic) {
      case ColorLogic.linearLowToHigh:
        if (v <= r['red']!) return ValueTone.red;
        if (v <= r['yellow']!) return ValueTone.yellow;
        return ValueTone.green;
      case ColorLogic.linearHighToLow:
        if (v <= r['green']!) return ValueTone.green;
        if (v <= r['yellow']!) return ValueTone.yellow;
        return ValueTone.red;
      case ColorLogic.bellCurve:
        if (v <= r['redLow']!) return ValueTone.red;
        if (v <= r['yellowLow']!) return ValueTone.yellow;
        if (v <= r['green']!) return ValueTone.green;
        if (v <= r['yellowHigh']!) return ValueTone.yellow;
        return ValueTone.red;
    }
  }

  /// Step of the −/+ buttons (SensorCard `STEP_BY_KEY`).
  double get step => switch (key) {
    'Soil_pH' => 0.1,
    'Electrochemical_Signal' => 10,
    'Nitrogen_Level' || 'Phosphorus_Level' || 'Potassium_Level' => 5,
    'Salinity' || 'TDS' => 10,
    _ => 1,
  };

  /// Temperatures may go below zero (SensorCard `ALLOWS_NEGATIVE`).
  bool get allowsNegative => key == 'Ambient_Temperature' || key == 'Soil_Temperature';

  /// Key for `validateField` (smart ranges). EC is entered in µS/cm here
  /// while the smart range is dS/m, so it is not range-checked.
  String? get validationKey => switch (key) {
    'Soil_pH' => 'pH',
    'Electrochemical_Signal' => null,
    _ => key,
  };
}

const _bell = ColorLogic.bellCurve;
const _up = ColorLogic.linearLowToHigh;
const _down = ColorLogic.linearHighToLow;

const allSensors = <SensorDef>[
  SensorDef(
    key: 'Soil_Moisture', historyKey: 'moisture', labelKey: 'soilM', unitKey: 'percent', unitFallback: '%',
    logic: _bell, ranges: {'redLow': 20, 'yellowLow': 40, 'green': 70, 'yellowHigh': 85, 'redHigh': 100},
    defaultManual: 50,
  ),
  SensorDef(
    key: 'Ambient_Temperature', historyKey: 'temperature', labelKey: 'ambT', unitKey: 'celsius', unitFallback: '°C',
    logic: _bell, ranges: {'redLow': 10, 'yellowLow': 18, 'green': 30, 'yellowHigh': 38, 'redHigh': 50},
    defaultManual: 25,
  ),
  SensorDef(
    key: 'Soil_Temperature', historyKey: 'soil_temp', labelKey: 'soilT', unitKey: 'celsius', unitFallback: '°C',
    logic: _bell, ranges: {'redLow': 10, 'yellowLow': 18, 'green': 30, 'yellowHigh': 38, 'redHigh': 50},
    defaultManual: 22,
  ),
  SensorDef(
    key: 'Humidity', historyKey: 'humidity', labelKey: 'hum', unitKey: 'percent', unitFallback: '%',
    logic: _bell, ranges: {'redLow': 20, 'yellowLow': 40, 'green': 70, 'yellowHigh': 85, 'redHigh': 100},
    defaultManual: 60,
  ),
  SensorDef(
    key: 'Soil_pH', historyKey: 'ph', labelKey: 'ph', unitKey: '',
    logic: _bell, ranges: {'redLow': 4.5, 'yellowLow': 5.5, 'green': 7.5, 'yellowHigh': 8.5, 'redHigh': 14},
    defaultManual: 6.5,
  ),
  SensorDef(
    key: 'Nitrogen_Level', historyKey: 'nitrogen', labelKey: 'nitrogen', unitKey: 'mg_kg', unitFallback: 'mg/kg',
    logic: _up, ranges: {'red': 50, 'yellow': 120, 'green': 300},
    defaultManual: 100,
  ),
  SensorDef(
    key: 'Phosphorus_Level', historyKey: 'phosphorus', labelKey: 'phosphorus', unitKey: 'mg_kg', unitFallback: 'mg/kg',
    logic: _up, ranges: {'red': 30, 'yellow': 80, 'green': 200},
    defaultManual: 50,
  ),
  SensorDef(
    key: 'Potassium_Level', historyKey: 'potassium', labelKey: 'potassium', unitKey: 'mg_kg', unitFallback: 'mg/kg',
    logic: _up, ranges: {'red': 80, 'yellow': 180, 'green': 400},
    defaultManual: 150,
  ),
  SensorDef(
    key: 'Electrochemical_Signal', historyKey: 'ec', labelKey: 'ec', unitKey: 'mS_cm', unitFallback: 'mS/cm',
    logic: _down, ranges: {'green': 0.5, 'yellow': 2.0, 'red': 3.0},
    defaultManual: 600, divideBy: 1000,
  ),
  SensorDef(
    key: 'Salinity', historyKey: 'salinity', labelKey: 'salinity', unitKey: 'mg_L', unitFallback: 'mg/L',
    logic: _down, ranges: {'green': 600, 'yellow': 1200, 'red': 3000},
    defaultManual: 800,
  ),
  SensorDef(
    key: 'TDS', historyKey: 'tds', labelKey: 'tds', unitKey: 'mg_L', unitFallback: 'mg/L',
    logic: _down, ranges: {'green': 500, 'yellow': 1000, 'red': 2500},
    defaultManual: 700,
  ),
  SensorDef(
    key: 'Epsilon', historyKey: 'epsilon', labelKey: 'epsilon', unitKey: '',
    logic: _up, ranges: {'red': 15, 'yellow': 35, 'green': 80},
    defaultManual: 30,
  ),
];

/// Series colour of each sensor's history chart (web `getSensorThemeColor`).
const sensorThemeColors = <String, int>{
  'Soil_Moisture': 0xFF3B82F6,
  'Ambient_Temperature': 0xFFF97316,
  'Soil_Temperature': 0xFFF97316,
  'Humidity': 0xFF06B6D4,
  'Soil_pH': 0xFFA855F7,
  'Nitrogen_Level': 0xFF84CC16,
  'Phosphorus_Level': 0xFF22C55E,
  'Potassium_Level': 0xFF10B981,
  'Electrochemical_Signal': 0xFF6366F1,
  'Salinity': 0xFF0EA5E9,
  'TDS': 0xFF3B82F6,
  'Epsilon': 0xFF8B5CF6,
};

/// Hard-coded 0 server-side: never a real reading.
const structurallyDead = {'Light_Intensity', 'Chlorophyll_Content', 'Chlorophyll'};

/// 0 is physically impossible for these, so 0 means "not installed".
const zeroMeansAbsent = {
  'Soil_pH',
  'Electrochemical_Signal',
  'Soil_Salinity',
  'Salinity',
  'TDS',
  'Epsilon',
  'Ambient_Temperature',
  'Humidity',
};

/// Web `buildIotData`: the presence rule of the report payload.
Map<String, double> buildIotData(Map<String, dynamic> sensors) {
  final out = <String, double>{};
  sensors.forEach((rawKey, v) {
    final key = (rawKey == 'Electrochemical_Signal' || rawKey == 'EC') ? 'Soil_Salinity' : rawKey;
    if (structurallyDead.contains(key)) return;
    final n = toD(v);
    if (n == null || !n.isFinite) return;
    if (n == 0 && zeroMeansAbsent.contains(key)) return;
    out[key] = n;
  });
  return out;
}

double round2(double v) => double.parse(v.toStringAsFixed(2));

/// Web `seriesTrend`: mean of the first third vs the last third (±5 %).
String _seriesTrend(List<double> vals) {
  if (vals.isEmpty) return 'stable';
  final third = (vals.length / 3).floor().clamp(1, vals.length);
  double mean(Iterable<double> a) => a.reduce((s, v) => s + v) / a.length;
  final first = mean(vals.take(third));
  final last = mean(vals.skip(vals.length - third));
  if (first == 0) return last == 0 ? 'stable' : 'rising';
  if (last > first * 1.05) return 'rising';
  if (last < first * 0.95) return 'falling';
  return 'stable';
}

String _pad2(int n) => n.toString().padLeft(2, '0');

String _historyPointLabel(String rawTs, String interval) {
  final d = DateTime.tryParse(rawTs);
  if (d == null) return rawTs.length > 16 ? rawTs.substring(0, 16) : rawTs;
  final mm = _pad2(d.month), dd = _pad2(d.day);
  if (interval == 'Years') return '${d.year}';
  if (interval == 'Months') return '${d.year}-$mm';
  if (interval == 'Days' || interval == 'Weeks') return '$mm-$dd';
  if (interval == 'Hours') return '$mm-$dd ${_pad2(d.hour)}:00';
  return '${_pad2(d.hour)}:${_pad2(d.minute)}';
}

String _historyStamp(String rawTs) {
  final d = DateTime.tryParse(rawTs);
  if (d == null) return rawTs.length > 32 ? rawTs.substring(0, 32) : rawTs;
  return '${d.year}-${_pad2(d.month)}-${_pad2(d.day)} '
      '${_pad2(d.hour)}:${_pad2(d.minute)}:${_pad2(d.second)}';
}

/// Web `buildIotHistory` (report `iot_history`). [rows] oldest → newest.
Map<String, dynamic>? buildIotHistory(
  List<HistoryRow> rows,
  Device? device,
  String interval,
  List<String> availableSensors,
) {
  if (rows.isEmpty) return null;
  const cap = 24;
  const metricsDef = [
    ('moisture', 'Soil_Moisture', '%'),
    ('soil_temp', 'Soil_Temperature', '°C'),
    ('temperature', 'Ambient_Temperature', '°C'),
    ('humidity', 'Humidity', '%'),
    ('ph', 'Soil_pH', ''),
    ('nitrogen', 'Nitrogen_Level', 'mg/kg'),
    ('phosphorus', 'Phosphorus_Level', 'mg/kg'),
    ('potassium', 'Potassium_Level', 'mg/kg'),
  ];
  final truncated = rows.length > cap;
  final kept = truncated ? rows.sublist(rows.length - cap) : rows;
  final hasManifest = availableSensors.isNotEmpty;

  final metrics = <Map<String, dynamic>>[];
  for (final (key, sensor, unit) in metricsDef) {
    if (metrics.length >= 8) break;
    final vals = [for (final r in kept) r[key]].whereType<double>().where((v) => v.isFinite).toList();
    if (vals.isEmpty) continue;
    if (hasManifest) {
      if (!availableSensors.contains(sensor)) continue;
    } else if (vals.every((v) => v == 0)) {
      continue;
    }
    final sum = vals.reduce((a, b) => a + b);
    metrics.add({
      'key': key,
      'unit': unit,
      'min': round2(vals.reduce((a, b) => a < b ? a : b)),
      'max': round2(vals.reduce((a, b) => a > b ? a : b)),
      'avg': round2(sum / vals.length),
      'latest': round2(vals.last),
      'trend': _seriesTrend(vals),
    });
  }
  final metricKeys = [for (final m in metrics) m['key'] as String];
  final points = [
    for (final r in kept)
      {
        't': _historyPointLabel(r.timestamp, interval),
        for (final k in metricKeys)
          if (r[k] != null && r[k]!.isFinite) k: r[k],
      },
  ];
  return {
    'device_id': device?.id,
    'device_name': device?.name ?? '',
    'interval': interval,
    'from': _historyStamp(kept.first.timestamp),
    'to': _historyStamp(kept.last.timestamp),
    'point_count': points.length,
    'truncated': truncated,
    'points': points,
    'metrics': metrics,
  };
}
