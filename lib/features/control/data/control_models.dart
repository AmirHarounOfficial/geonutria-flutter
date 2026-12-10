import 'dart:convert';

import 'package:equatable/equatable.dart';

/// Actuator kinds the backend's `actuators.device_type` enum allows.
enum ActuatorType { pump, led, rgb, valve, fan, other }

ActuatorType actuatorTypeFrom(String? raw) => switch (raw) {
  'Pump' => ActuatorType.pump,
  'LED' => ActuatorType.led,
  'RGB' => ActuatorType.rgb,
  'Valve' => ActuatorType.valve,
  'Fan' => ActuatorType.fan,
  _ => ActuatorType.other,
};

/// `ACTUATOR_META[type].label` in ControlAutomationView.js: the `t.control`
/// key holding the type's display name.
const kActuatorTypeLabelKey = <String, String>{
  'Pump': 'pump',
  'LED': 'led',
  'RGB': 'rgb',
  'Valve': 'valve',
  'Fan': 'fan',
  'Other': 'other',
};

/// A controllable device from `GET /control/actuators`.
class Actuator extends Equatable {
  const Actuator({
    required this.id,
    required this.name,
    required this.type,
    this.rawType,
    this.state = const {},
    this.publishTopic,
    this.subscribeTopic,
    this.location,
    this.farmId,
    this.updatedAt,
  });

  final int id;
  final String name;
  final ActuatorType type;

  /// `device_type` exactly as stored (Pump|LED|RGB|Valve|Fan|Other).
  final String? rawType;

  /// Server-side view, e.g. `{"power": "on", "brightness": 80, "r": 255}`.
  final Map<String, dynamic> state;

  final String? publishTopic;
  final String? subscribeTopic;
  final String? location;
  final int? farmId;
  final String? updatedAt;

  bool get supportsBrightness =>
      type == ActuatorType.led || type == ActuatorType.rgb;
  bool get supportsColour => type == ActuatorType.rgb;

  int get brightness => toInt(state['brightness']) ?? 100;

  ({int r, int g, int b}) get colour => (
    r: toInt(state['r']) ?? 255,
    g: toInt(state['g']) ?? 200,
    b: toInt(state['b']) ?? 100,
  );

  factory Actuator.fromJson(Map<String, dynamic> j) => Actuator(
    id: toInt(j['id']) ?? 0,
    name: (j['device_name'] ?? '').toString(),
    type: actuatorTypeFrom(j['device_type']?.toString()),
    rawType: j['device_type']?.toString(),
    state: asMap(maybeParseJson(j['state'])),
    publishTopic: j['mqtt_publish_topic']?.toString(),
    subscribeTopic: j['mqtt_subscribe_topic']?.toString(),
    location: _nonEmpty(j['installed_location']),
    farmId: toInt(j['farm_id']),
    updatedAt: (j['updated_at'] ?? j['last_updated'])?.toString(),
  );

  @override
  List<Object?> get props => [
    id,
    name,
    type,
    rawType,
    state,
    publishTopic,
    location,
    updatedAt,
  ];
}

/// Live view of one actuator from `/control/actuators/states/all`.
class ActuatorLiveState extends Equatable {
  const ActuatorLiveState({this.dbState = const {}, this.mqttFeedback});

  final Map<String, dynamic> dbState;

  /// Raw payload last heard on the actuator's subscribe topic, if any.
  final String? mqttFeedback;

  /// True when the MQTT feedback alone reads as on (web: `ON`, `1`, `on`).
  bool get feedbackOn =>
      mqttFeedback == 'ON' || mqttFeedback == '1' || mqttFeedback == 'on';

  /// Kept for callers outside this feature: stored power or MQTT feedback.
  bool get isOn {
    final power = dbState['power']?.toString().toLowerCase();
    return power == 'on' || feedbackOn;
  }

  factory ActuatorLiveState.fromJson(Map<String, dynamic> j) =>
      ActuatorLiveState(
        dbState: asMap(j['db_state']),
        mqttFeedback: j['mqtt_feedback']?.toString(),
      );

  @override
  List<Object?> get props => [dbState, mqttFeedback];
}

/// What starts a schedule. Matches the backend enum.
enum TriggerType { cron, threshold, aiSuggested }

TriggerType triggerTypeFrom(String? raw) => switch (raw) {
  'threshold' => TriggerType.threshold,
  'ai_suggested' => TriggerType.aiSuggested,
  _ => TriggerType.cron,
};

/// A sensor device offered as a threshold source (`/control/sensor-devices`).
class SensorDevice extends Equatable {
  const SensorDevice({
    required this.id,
    required this.name,
    this.metrics = const [],
  });

  final int id;
  final String name;
  final List<String> metrics;

  factory SensorDevice.fromJson(Map<String, dynamic> j) => SensorDevice(
    id: toInt(j['id']) ?? 0,
    name: (j['device_name'] ?? 'Device ${j['id']}').toString(),
    metrics: (j['metrics'] is List)
        ? (j['metrics'] as List).map((e) => '$e').toList()
        : const [],
  );

  @override
  List<Object?> get props => [id, name, metrics];
}

/// An automation schedule from `GET /control/schedules`.
///
/// [raw] keeps the row as served, so the report payload and the editor read
/// exactly the fields the web reads.
class Schedule extends Equatable {
  const Schedule({
    this.id,
    required this.actuatorId,
    this.name,
    required this.triggerTypeRaw,
    this.cronExpression,
    this.thresholdConfig,
    this.actionPayload = const {},
    this.isActive = true,
    this.aiExplanation,
    this.actuatorName,
    this.actuatorType,
    this.raw = const {},
  });

  final int? id;
  final int actuatorId;
  final String? name;

  /// `trigger_type` exactly as stored (`cron`, `threshold`, `ai_suggested`…).
  final String? triggerTypeRaw;
  final String? cronExpression;

  /// `{sensor, operator, value, device_id}` for threshold triggers.
  final Map<String, dynamic>? thresholdConfig;

  /// `{action: 'on'|'off', duration_minutes?: int}`.
  final Map<String, dynamic> actionPayload;

  final bool isActive;
  final String? aiExplanation;
  final String? actuatorName;
  final String? actuatorType;
  final Map<String, dynamic> raw;

  TriggerType get triggerType => triggerTypeFrom(triggerTypeRaw);
  String get action => (actionPayload['action'] ?? '').toString();
  int? get durationMinutes => toInt(actionPayload['duration_minutes']);

  factory Schedule.fromJson(Map<String, dynamic> j) => Schedule(
    id: toInt(j['id']),
    actuatorId: toInt(j['actuator_id']) ?? 0,
    name: _nonEmpty(j['schedule_name']),
    triggerTypeRaw: j['trigger_type']?.toString(),
    cronExpression: _nonEmpty(j['cron_expression']),
    thresholdConfig: asMapOrNull(maybeParseJson(j['threshold_config'])),
    actionPayload: asMap(maybeParseJson(j['action_payload'])),
    isActive: asBool(j['is_active']),
    aiExplanation: _nonEmpty(j['ai_explanation']),
    actuatorName: _nonEmpty(j['actuator_name']),
    actuatorType: _nonEmpty(j['actuator_type'] ?? j['device_type']),
    raw: j,
  );

  @override
  List<Object?> get props => [
    id,
    actuatorId,
    name,
    triggerTypeRaw,
    cronExpression,
    thresholdConfig,
    actionPayload,
    isActive,
    aiExplanation,
    actuatorName,
    actuatorType,
  ];
}

// ── Automation status (`GET /control/automation-status`) ─────────────────────

/// Threshold proximity of a sensor rule.
class RuleThreshold extends Equatable {
  const RuleThreshold({
    this.sensor,
    this.labelAr,
    this.labelEn,
    this.current,
    this.unit = '',
    this.operator,
    this.value,
    this.closeness = 0,
    this.state = 'no_data',
  });

  final String? sensor;
  final String? labelAr;
  final String? labelEn;
  final double? current;
  final String unit;
  final String? operator;
  final dynamic value;
  final double closeness;
  final String state;

  factory RuleThreshold.fromJson(Map<String, dynamic> j) => RuleThreshold(
    sensor: j['sensor']?.toString(),
    labelAr: _nonEmpty(j['label_ar']),
    labelEn: _nonEmpty(j['label_en']),
    current: toDouble(j['current']),
    unit: (j['unit'] ?? '').toString(),
    operator: j['operator']?.toString(),
    value: j['value'],
    closeness: toDouble(j['closeness']) ?? 0,
    state: (j['state'] ?? 'no_data').toString(),
  );

  @override
  List<Object?> get props => [sensor, current, operator, value, closeness, state];
}

/// One schedule as seen by the automation engine.
class StatusSchedule extends Equatable {
  const StatusSchedule({
    required this.id,
    this.actuatorId,
    this.triggerType,
    this.isActive = false,
    this.nextRunAt,
    this.action = 'on',
    this.lastStatus,
    this.lastError,
    this.threshold,
  });

  final int id;
  final int? actuatorId;
  final String? triggerType;
  final bool isActive;
  final String? nextRunAt;
  final String action;
  final String? lastStatus;
  final String? lastError;
  final RuleThreshold? threshold;

  factory StatusSchedule.fromJson(Map<String, dynamic> j) => StatusSchedule(
    id: toInt(j['id']) ?? 0,
    actuatorId: toInt(j['actuator_id']),
    triggerType: j['trigger_type']?.toString(),
    isActive: asBool(j['is_active']),
    nextRunAt: _nonEmpty(j['next_run_at']),
    action: (j['action'] ?? 'on').toString(),
    lastStatus: j['last_status']?.toString(),
    lastError: _nonEmpty(j['last_error']),
    threshold: j['threshold'] is Map
        ? RuleThreshold.fromJson(asMap(j['threshold']))
        : null,
  );

  @override
  List<Object?> get props => [
    id,
    actuatorId,
    triggerType,
    isActive,
    nextRunAt,
    action,
    lastStatus,
    lastError,
    threshold,
  ];
}

/// Per-actuator timers: a pending timed OFF and/or the next scheduled event.
class ActuatorAutomation extends Equatable {
  const ActuatorAutomation({
    this.pendingOffAt,
    this.nextAt,
    this.nextAction,
    this.nextName,
  });

  final String? pendingOffAt;
  final String? nextAt;
  final String? nextAction;
  final String? nextName;

  bool get hasNext => nextAt != null || nextAction != null;

  factory ActuatorAutomation.fromJson(Map<String, dynamic> j) {
    final pending = asMapOrNull(j['pending_off']);
    final next = asMapOrNull(j['next_event']);
    return ActuatorAutomation(
      pendingOffAt: pending == null ? null : _nonEmpty(pending['at']),
      nextAt: next == null ? null : _nonEmpty(next['at']),
      nextAction: next == null ? null : (next['action'] ?? '').toString(),
      nextName: next == null ? null : _nonEmpty(next['name']),
    );
  }

  /// Web truthiness: `info.pending_off` / `info.next_event` objects exist.
  bool get hasPending => pendingOffAt != null;

  @override
  List<Object?> get props => [pendingOffAt, nextAt, nextAction, nextName];
}

class AutomationStatus extends Equatable {
  const AutomationStatus({
    this.schedules = const [],
    this.actuators = const {},
  });

  final List<StatusSchedule> schedules;

  /// Keyed by actuator id as a string (the server's keys).
  final Map<String, ActuatorAutomation> actuators;

  factory AutomationStatus.fromJson(Map<String, dynamic> j) {
    final acts = <String, ActuatorAutomation>{};
    final rawActs = j['actuators'];
    if (rawActs is Map) {
      for (final e in rawActs.entries) {
        if (e.value is Map) {
          acts['${e.key}'] = ActuatorAutomation.fromJson(asMap(e.value));
        }
      }
    }
    return AutomationStatus(
      schedules: (j['schedules'] is List)
          ? (j['schedules'] as List)
                .whereType<Map>()
                .map((e) => StatusSchedule.fromJson(asMap(e)))
                .toList()
          : const [],
      actuators: acts,
    );
  }

  /// `rulesByActuator`: active threshold rules with proximity data.
  Map<int, List<StatusSchedule>> get rulesByActuator {
    final map = <int, List<StatusSchedule>>{};
    for (final sc in schedules) {
      if (sc.triggerType == 'threshold' &&
          sc.isActive &&
          sc.threshold != null &&
          sc.actuatorId != null) {
        (map[sc.actuatorId!] ??= []).add(sc);
      }
    }
    return map;
  }

  Map<int, StatusSchedule> get byId => {for (final s in schedules) s.id: s};

  @override
  List<Object?> get props => [schedules, actuators];
}

// ── Metric labels (ScheduleBuilderModal.js) ──────────────────────────────────

const kMetricLabelsEn = <String, String>{
  'soil_moisture': 'Soil Moisture',
  'soil_temp': 'Soil Temperature',
  'soil_ph': 'Soil pH',
  'nitrogen_n': 'Nitrogen (N)',
  'phosphorus_p': 'Phosphorus (P)',
  'potassium_k': 'Potassium (K)',
  'salinity': 'Salinity',
  'ec': 'EC Signal',
  'ambient_temp': 'Ambient Temperature',
  'ambient_humidity': 'Humidity',
};

const kMetricLabelsAr = <String, String>{
  'soil_moisture': 'رطوبة التربة',
  'soil_temp': 'حرارة التربة',
  'soil_ph': 'حموضة التربة (pH)',
  'nitrogen_n': 'النيتروجين (N)',
  'phosphorus_p': 'الفوسفور (P)',
  'potassium_k': 'البوتاسيوم (K)',
  'salinity': 'الملوحة',
  'ec': 'التوصيل الكهربي (EC)',
  'ambient_temp': 'حرارة الجو',
  'ambient_humidity': 'رطوبة الجو',
};

/// Kept for older callers: the English metric labels.
const kStandardMetrics = kMetricLabelsEn;

/// The five comparisons the builder offers, with their display glyphs.
const kThresholdOperators = <String, String>{
  '<': '<',
  '>': '>',
  '<=': '≤',
  '>=': '≥',
  '==': '==',
};

// ── Cron helpers ─────────────────────────────────────────────────────────────

/// Weekday chips, Mon-first (`DAY_KEYS`).
const kScheduleDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const _cronDayNumber = {
  'Mon': 1,
  'Tue': 2,
  'Wed': 3,
  'Thu': 4,
  'Fri': 5,
  'Sat': 6,
  'Sun': 0,
};

const _cronDayNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

/// `compileCron` from ScheduleBuilderModal.js. "Once" is a daily cron; the
/// server deactivates the rule after its first run.
String compileCron({
  required String frequency,
  required List<String> selectedDays,
  required String hour,
  required String minute,
}) {
  final h = int.tryParse(hour.trim()) ?? 0;
  final m = int.tryParse(minute.trim()) ?? 0;
  if (frequency == 'once') return '$m $h * * *';
  final nums = selectedDays.map((d) => _cronDayNumber[d]).whereType<int>()
      .toList()
    ..sort();
  return '$m $h * * ${nums.isEmpty ? '*' : nums.join(',')}';
}

/// `parseCron` from ScheduleBuilderModal.js. A `*` day-of-week reads as once.
({String frequency, List<String> selectedDays, String hour, String minute})
parseCron(String? cron) {
  const fallback = (
    frequency: 'recurring',
    selectedDays: <String>[],
    hour: '8',
    minute: '0',
  );
  if (cron == null || cron.isEmpty) return fallback;
  final parts = cron.trim().split(RegExp(r'\s+'));
  if (parts.length < 5) return fallback;
  final minute = parts[0];
  final hour = parts[1];
  final dow = parts[4];
  if (dow == '*') {
    return (
      frequency: 'once',
      selectedDays: <String>[],
      hour: hour,
      minute: minute,
    );
  }
  final days = <String>[
    for (final d in dow.split(','))
      if (_jsParseInt(d) case final n? when n >= 0 && n <= 6) _cronDayNames[n],
  ];
  return (
    frequency: 'recurring',
    selectedDays: days,
    hour: hour,
    minute: minute,
  );
}

/// `cronToHuman` from ControlAutomationView.js: `{hour, minute, days}` or
/// null when day-of-month / month are not `*`.
({int hour, int minute, List<String> days})? cronToHuman(String? expr) {
  final parts = (expr ?? '').trim().split(RegExp(r'\s+'));
  if (parts.length < 5) return null;
  final dom = parts[2];
  final month = parts[3];
  final dowRaw = parts[4];
  if (dom != '*' || month != '*') return null;
  final hour = _jsParseInt(parts[1]);
  final minute = _jsParseInt(parts[0]);
  if (hour == null || minute == null) return null;

  final days = <String>[];
  void pushDay(int n) {
    final idx = ((n % 7) + 7) % 7;
    final name = _cronDayNames[idx];
    if (!days.contains(name)) days.add(name);
  }

  if (dowRaw == '*') {
    days.addAll(_cronDayNames);
  } else {
    for (final token in dowRaw.split(',')) {
      if (token.contains('-')) {
        final bounds = token.split('-').map(_jsParseInt).toList();
        if (bounds.length < 2 || bounds[0] == null || bounds[1] == null) {
          return null;
        }
        for (var i = bounds[0]!; i <= bounds[1]!; i++) {
          pushDay(i);
        }
      } else {
        final n = _jsParseInt(token);
        if (n == null) return null;
        pushDay(n);
      }
    }
  }
  return (hour: hour, minute: minute, days: days);
}

/// JS `parseInt(s, 10)`: leading integer digits, else null.
int? _jsParseInt(String s) {
  final m = RegExp(r'^\s*([+-]?\d+)').firstMatch(s);
  return m == null ? null : int.tryParse(m.group(1)!);
}

// ── Small JSON helpers ───────────────────────────────────────────────────────

/// `maybeParseJson`: strings are parsed when they hold JSON.
dynamic maybeParseJson(dynamic value) {
  if (value is! String) return value;
  try {
    return jsonDecode(value);
  } catch (_) {
    return value;
  }
}

int? toInt(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse('$v') ?? double.tryParse('$v')?.toInt();
}

double? toDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse('$v');
}

bool asBool(dynamic v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = v?.toString().toLowerCase();
  return s == 'true' || s == '1';
}

Map<String, dynamic> asMap(dynamic v) =>
    v is Map ? v.map((k, val) => MapEntry('$k', val)) : <String, dynamic>{};

Map<String, dynamic>? asMapOrNull(dynamic v) => v is Map ? asMap(v) : null;

String? _nonEmpty(dynamic v) {
  if (v == null) return null;
  final s = v.toString();
  return s.isEmpty ? null : s;
}
