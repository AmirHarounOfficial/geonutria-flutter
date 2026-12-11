import '../../../core/network/api_client.dart';
import '../../../core/network/sse.dart';
import 'control_models.dart';

/// The backend's `/control` router, called exactly as the web
/// `ControlAutomationView.js`, `AutomationTimer.js`, `ScheduleBuilderModal.js`
/// and `IrrigationPlanModal.js` call it.
class ControlRepository {
  ControlRepository(this._api);

  final ApiClient _api;

  ApiClient get api => _api;

  int? get userId => _api.userId;

  // ── Actuators ──────────────────────────────────────────────────────────
  Future<List<Actuator>> actuators() async {
    final data = await _api.get('/control/actuators', query: _api.authQuery());
    if (data is! List) return const [];
    return data.whereType<Map>().map((e) => Actuator.fromJson(asMap(e))).toList();
  }

  /// `states{[id]: {db_state, mqtt_feedback}}`, keyed by actuator id.
  Future<Map<int, ActuatorLiveState>> actuatorStates() async {
    final data = await _api.get(
      '/control/actuators/states/all',
      query: _api.authQuery(),
    );
    final states = (data is Map) ? data['states'] : null;
    if (states is! Map) return const {};
    final out = <int, ActuatorLiveState>{};
    for (final entry in states.entries) {
      final id = int.tryParse('${entry.key}');
      if (id == null || entry.value is! Map) continue;
      out[id] = ActuatorLiveState.fromJson(asMap(entry.value));
    }
    return out;
  }

  /// `POST /control/actuators/{id}/command` with `{user_id, ...command}`:
  /// `{action: on|off}`, `{action: set_rgb, value: {r,g,b,brightness}}` or
  /// `{action: set_brightness, value: 0-100}`.
  Future<void> command(int actuatorId, Map<String, dynamic> command) async {
    await _api.post(
      '/control/actuators/$actuatorId/command',
      body: {'user_id': _api.userId, ...command},
    );
  }

  // ── Schedules ──────────────────────────────────────────────────────────
  Future<List<Schedule>> schedules() async {
    final data = await _api.get('/control/schedules', query: _api.authQuery());
    if (data is! List) return const [];
    return data.whereType<Map>().map((e) => Schedule.fromJson(asMap(e))).toList();
  }

  /// [withUser] false sends the body as given (the irrigation planner does
  /// not send `user_id`; the server fills in the caller's own id).
  Future<void> createSchedule(
    Map<String, dynamic> payload, {
    bool withUser = true,
  }) async {
    await _api.post(
      '/control/schedules',
      body: withUser ? {...payload, 'user_id': _api.userId} : payload,
    );
  }

  Future<void> updateSchedule(int id, Map<String, dynamic> payload) async {
    await _api.put(
      '/control/schedules/$id',
      body: {...payload, 'user_id': _api.userId},
    );
  }

  Future<void> toggleSchedule(int id) async {
    await _api.post('/control/schedules/$id/toggle', query: _api.authQuery());
  }

  Future<void> deleteSchedule(int id) async {
    await _api.delete('/control/schedules/$id', query: _api.authQuery());
  }

  // ── Threshold sources ──────────────────────────────────────────────────
  Future<List<SensorDevice>> sensorDevices() async {
    final data = await _api.get(
      '/control/sensor-devices',
      query: _api.authQuery(),
    );
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => SensorDevice.fromJson(asMap(e)))
        .toList();
  }

  // ── Automation status (AutomationTimer.js) ─────────────────────────────
  /// Returns the parsed status and the raw `server_time`.
  Future<({AutomationStatus status, String? serverTime})>
  automationStatus() async {
    final data = await _api.get('/control/automation-status');
    final map = asMap(data);
    return (
      status: AutomationStatus.fromJson(map),
      serverTime: map['server_time']?.toString(),
    );
  }

  // ── AI suggestions ─────────────────────────────────────────────────────
  /// `POST /control/suggest-automation-stream` with `{user_id, lang}`.
  Stream<SseEvent> suggestAutomationStream({required String lang}) {
    return _api.streamSse(
      '/control/suggest-automation-stream',
      body: {'user_id': _api.userId, 'lang': lang},
    );
  }

  // ── Irrigation plan (IrrigationPlanModal.js) ───────────────────────────
  Future<Map<String, dynamic>> contextMe() async => asMap(await _api.get('/context/me'));

  Future<Map<String, dynamic>> irrigationPlan(Map<String, dynamic> body) async =>
      asMap(await _api.post('/control/irrigation-plan', body: body));
}
