import 'dart:async';
import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/app_lang.dart';
import '../../../core/network/app_events.dart';
import '../../dashboard/bloc/history_cubit.dart' show LoadState;
import '../data/control_models.dart';
import '../data/control_repository.dart';

const _unset = Object();

class ControlState extends Equatable {
  const ControlState({
    this.state = LoadState.initial,
    this.actuators = const [],
    this.liveStates = const {},
    this.schedules = const [],
    this.automation,
    this.suggesting = false,
    this.streamContent = '',
    this.thinkingContent = '',
    this.isThinking = false,
    this.isComplete = false,
    this.suggestionError = '',
    this.parsedSchedule = const [],
    this.parsedExplanation = '',
    this.applyingAll = false,
    this.error,
  });

  /// `loading` in the web view: true only during the first load.
  final LoadState state;
  final List<Actuator> actuators;

  /// Live state per actuator id, refreshed every 5 s.
  final Map<int, ActuatorLiveState> liveStates;
  final List<Schedule> schedules;

  /// Last `/control/automation-status` answer (kept when a refresh fails).
  final AutomationStatus? automation;

  // ── AI suggestion (web `suggesting`, `streamContent`, …) ──────────────
  final bool suggesting;
  final String streamContent;
  final String thinkingContent;
  final bool isThinking;
  final bool isComplete;
  final String suggestionError;
  final List<Map<String, dynamic>> parsedSchedule;
  final String parsedExplanation;
  final bool applyingAll;

  final String? error;

  /// Web `ActuatorCard.isOn`: stored power on/ON, or MQTT feedback ON/1/on.
  bool isOn(Actuator a) {
    final power = a.state['power'];
    if (power == 'on' || power == 'ON') return true;
    return liveStates[a.id]?.feedbackOn ?? false;
  }

  ControlState copyWith({
    LoadState? state,
    List<Actuator>? actuators,
    Map<int, ActuatorLiveState>? liveStates,
    List<Schedule>? schedules,
    Object? automation = _unset,
    bool? suggesting,
    String? streamContent,
    String? thinkingContent,
    bool? isThinking,
    bool? isComplete,
    String? suggestionError,
    List<Map<String, dynamic>>? parsedSchedule,
    String? parsedExplanation,
    bool? applyingAll,
    Object? error = _unset,
  }) => ControlState(
    state: state ?? this.state,
    actuators: actuators ?? this.actuators,
    liveStates: liveStates ?? this.liveStates,
    schedules: schedules ?? this.schedules,
    automation: identical(automation, _unset)
        ? this.automation
        : automation as AutomationStatus?,
    suggesting: suggesting ?? this.suggesting,
    streamContent: streamContent ?? this.streamContent,
    thinkingContent: thinkingContent ?? this.thinkingContent,
    isThinking: isThinking ?? this.isThinking,
    isComplete: isComplete ?? this.isComplete,
    suggestionError: suggestionError ?? this.suggestionError,
    parsedSchedule: parsedSchedule ?? this.parsedSchedule,
    parsedExplanation: parsedExplanation ?? this.parsedExplanation,
    applyingAll: applyingAll ?? this.applyingAll,
    error: identical(error, _unset) ? this.error : error as String?,
  );

  @override
  List<Object?> get props => [
    state,
    actuators,
    liveStates,
    schedules,
    automation,
    suggesting,
    streamContent,
    thinkingContent,
    isThinking,
    isComplete,
    suggestionError,
    parsedSchedule,
    parsedExplanation,
    applyingAll,
    error,
  ];
}

/// Port of the state and handlers of web `ControlAutomationView.js` plus
/// `useAutomationStatus` from `AutomationTimer.js`.
///
/// Timings match the web: actuator states poll every 5 s; after a command the
/// states are re-read after 500 ms and the actuator list after 1000 ms;
/// automation status polls every 20 s, ticks every second and reloads on
/// [AutomationChanged].
class ControlCubit extends Cubit<ControlState> {
  ControlCubit(this._repo) : super(const ControlState()) {
    _automationSub = AppEvents.on<AutomationChanged>(
      (_) => loadAutomationStatus(),
    );
  }

  final ControlRepository _repo;

  ControlRepository get repo => _repo;

  static const _statesPoll = Duration(seconds: 5);
  static const _statusPoll = Duration(seconds: 20);
  static const _afterCommandState = Duration(milliseconds: 500);
  static const _afterCommandList = Duration(milliseconds: 1000);

  Timer? _poll;
  Timer? _statusTimer;
  Timer? _tickTimer;
  StreamSubscription<AutomationChanged>? _automationSub;

  /// Local clock, bumped every second for the countdowns (web `now`).
  final ValueNotifier<int> tick = ValueNotifier<int>(
    DateTime.now().millisecondsSinceEpoch,
  );

  /// Server clock minus local clock, in ms (web `skewRef`).
  int _skewMs = 0;

  // Report payload snapshot (web `controlSnapshotRef` / `lastControlSigRef`).
  Map<String, dynamic> _snapshot = {
    'generated_at': null,
    'actuators': <dynamic>[],
    'schedules': <dynamic>[],
    'ai_suggestions': <dynamic>[],
  };
  String _lastSig = '';

  // ── Loading ────────────────────────────────────────────────────────────
  Future<void> load() async {
    if (_repo.userId == null) return;
    emit(state.copyWith(state: LoadState.loading, error: null));
    await Future.wait([
      fetchActuators(),
      fetchStates(),
      fetchSchedules(),
    ]);
    if (isClosed) return;
    emit(state.copyWith(state: LoadState.loaded));
    _poll ??= Timer.periodic(_statesPoll, (_) => fetchStates());
    _startAutomationStatus();
  }

  Future<void> fetchActuators() async {
    try {
      final list = await _repo.actuators();
      if (isClosed) return;
      emit(state.copyWith(actuators: list));
      _commitStatic(force: true);
    } catch (e) {
      debugPrint('Fetch actuators error: $e');
    }
  }

  Future<void> fetchStates() async {
    if (isClosed) return;
    try {
      final states = await _repo.actuatorStates();
      if (isClosed) return;
      emit(state.copyWith(liveStates: states));
      _commitStatic();
    } catch (e) {
      debugPrint('Fetch states error: $e');
    }
  }

  Future<void> fetchSchedules() async {
    try {
      final list = await _repo.schedules();
      if (isClosed) return;
      emit(state.copyWith(schedules: list));
      _commitStatic(force: true);
    } catch (e) {
      debugPrint('Fetch schedules error: $e');
    }
  }

  // ── Automation status (useAutomationStatus) ────────────────────────────
  void _startAutomationStatus() {
    if (_statusTimer != null) return;
    loadAutomationStatus();
    _statusTimer = Timer.periodic(_statusPoll, (_) => loadAutomationStatus());
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      tick.value = DateTime.now().millisecondsSinceEpoch;
    });
  }

  Future<void> loadAutomationStatus() async {
    if (isClosed || _repo.userId == null) return;
    try {
      final res = await _repo.automationStatus();
      if (isClosed) return;
      final server = DateTime.tryParse(res.serverTime ?? '');
      if (server != null) {
        _skewMs =
            server.millisecondsSinceEpoch -
            DateTime.now().millisecondsSinceEpoch;
      }
      emit(state.copyWith(automation: res.status));
    } catch (_) {
      // keep last status
    }
  }

  /// Web `secondsUntil(iso)`: whole seconds left, never negative.
  int? secondsUntil(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final at = DateTime.tryParse(iso);
    if (at == null) return null;
    final ms = at.millisecondsSinceEpoch - (tick.value + _skewMs);
    final s = (ms / 1000).round();
    return s < 0 ? 0 : s;
  }

  // ── Commands ───────────────────────────────────────────────────────────
  /// Sends a command, then re-reads states (500 ms) and the actuator list
  /// (1000 ms). Rethrows so the card can revert its optimistic switch.
  Future<void> command(int actuatorId, Map<String, dynamic> command) async {
    try {
      await _repo.command(actuatorId, command);
      Future.delayed(_afterCommandState, fetchStates);
      Future.delayed(_afterCommandList, fetchActuators);
      AppEvents.emit(const AutomationChanged());
    } catch (e) {
      debugPrint('Command error: $e');
      rethrow;
    }
  }

  // ── Schedules ──────────────────────────────────────────────────────────
  Future<void> toggleSchedule(int id) async {
    try {
      await _repo.toggleSchedule(id);
      fetchSchedules();
      AppEvents.emit(const AutomationChanged());
    } catch (e) {
      debugPrint('Toggle schedule error: $e');
    }
  }

  /// No confirmation, as on the web.
  Future<void> deleteSchedule(int id) async {
    try {
      await _repo.deleteSchedule(id);
      fetchSchedules();
      AppEvents.emit(const AutomationChanged());
    } catch (e) {
      debugPrint('Delete schedule error: $e');
    }
  }

  /// Builder save (`handleSaveSchedule`). Returns null on success, else the
  /// error text (also shown as `suggestionError`, as on the web).
  Future<String?> saveSchedule(Map<String, dynamic> payload, int? id) async {
    try {
      if (id != null) {
        await _repo.updateSchedule(id, payload);
      } else {
        await _repo.createSchedule(payload);
      }
      fetchSchedules();
      AppEvents.emit(const AutomationChanged());
      return null;
    } catch (e) {
      debugPrint('Save schedule error: $e');
      final msg = _message(e, 'Failed to save schedule');
      if (!isClosed) emit(state.copyWith(suggestionError: msg));
      return msg;
    }
  }

  Future<List<SensorDevice>> fetchSensorDevices() async {
    try {
      return await _repo.sensorDevices();
    } catch (e) {
      debugPrint('Fetch sensor devices error: $e');
      return const [];
    }
  }

  // ── AI suggestion (streaming) ──────────────────────────────────────────
  Future<void> generateSchedule() async {
    if (state.suggesting) return;
    emit(
      state.copyWith(
        suggesting: true,
        suggestionError: '',
        parsedSchedule: const [],
        parsedExplanation: '',
        streamContent: '',
        thinkingContent: '',
        isThinking: true,
        isComplete: false,
      ),
    );

    final full = StringBuffer();
    var connected = false;
    try {
      AppEvents.emit(const RefreshCredits());
      final lang = AppLang.isAr ? 'ar' : 'en';
      await for (final ev in _repo.suggestAutomationStream(lang: lang)) {
        connected = true;
        if (isClosed) return;
        if (ev.error != null) {
          emit(state.copyWith(suggestionError: ev.error));
          continue;
        }
        if (ev.reasoning != null && ev.reasoning!.isNotEmpty) {
          emit(
            state.copyWith(
              thinkingContent: state.thinkingContent + ev.reasoning!,
            ),
          );
        }
        if (ev.content != null && ev.content!.isNotEmpty) {
          full.write(ev.content);
          emit(
            state.copyWith(
              isThinking: false,
              streamContent: state.streamContent + ev.content!,
            ),
          );
        }
      }
      if (isClosed) return;

      final fullContent = full.toString();
      final parsed = parseSuggestion(fullContent);
      emit(
        state.copyWith(
          isComplete: true,
          suggesting: false,
          isThinking: false,
          parsedSchedule: parsed.schedule,
          parsedExplanation: parsed.explanation,
        ),
      );

      // Report payload: written from the local accumulator, before
      // "apply all" can clear the parsed state.
      _snapshot = {
        ..._snapshot,
        'generated_at': DateTime.now().toUtc().toIso8601String(),
        'ai_suggestions': parsed.schedule.take(10).toList(),
      };
      _repo.api.reports.record('control', {
        'control_automation': Map<String, dynamic>.of(_snapshot),
        'control_ai_text': stripAiArtifacts(parsed.explanation),
      }, lang: lang);
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          suggesting: false,
          isThinking: false,
          suggestionError: connected
              ? _message(e, 'Failed to start suggestion')
              : 'Failed to connect to AI engine',
        ),
      );
    }
  }

  /// DiagnosticsPanel "new analysis".
  void clearStream() {
    emit(
      state.copyWith(streamContent: '', thinkingContent: '', isComplete: false),
    );
  }

  /// Posts every suggested rule in order, with the web defaults.
  Future<void> applyAllSchedules() async {
    if (state.parsedSchedule.isEmpty || state.applyingAll) return;
    emit(state.copyWith(applyingAll: true));
    final explanation = state.parsedExplanation;
    try {
      for (final rule in state.parsedSchedule) {
        await _repo.createSchedule({
          'actuator_id': rule['actuator_id'],
          'schedule_name': _truthy(rule['schedule_name'])
              ? rule['schedule_name']
              : 'AI Schedule',
          'trigger_type': _truthy(rule['trigger_type'])
              ? rule['trigger_type']
              : 'cron',
          'cron_expression': _truthy(rule['cron_expression'])
              ? rule['cron_expression']
              : null,
          'threshold_config': _truthy(rule['threshold_config'])
              ? rule['threshold_config']
              : null,
          if (rule.containsKey('action_payload'))
            'action_payload': rule['action_payload'],
          'is_active': true,
          'ai_explanation': explanation.isEmpty
              ? null
              : explanation.substring(
                  0,
                  explanation.length > 500 ? 500 : explanation.length,
                ),
        });
      }
      await fetchSchedules();
      if (!isClosed) {
        emit(state.copyWith(parsedSchedule: const [], parsedExplanation: ''));
      }
    } catch (e) {
      debugPrint('Apply schedule error: $e');
    }
    if (!isClosed) emit(state.copyWith(applyingAll: false));
  }

  // ── Report payload: static control block ───────────────────────────────
  /// Builds `control_automation` like the web. [force] re-records even when
  /// the signature is unchanged, because the HTTP layer's own capture of
  /// `/control/actuators` and `/control/schedules` overwrites the block.
  void _commitStatic({bool force = false}) {
    final actuators = state.actuators;
    final schedules = state.schedules;
    if (actuators.isEmpty && schedules.isEmpty) return;

    final builtActuators = actuators.take(20).map((a) {
      final fb = state.liveStates[a.id]?.mqttFeedback;
      final power =
          ('${a.state['power']}'.toLowerCase() == 'on' ||
              const ['ON', '1', 'on'].contains(fb))
          ? 'on'
          : 'off';
      return <String, dynamic>{
        'id': a.id,
        'device_name': a.name,
        'device_type': a.rawType ?? 'Other',
        'installed_location': a.location,
        'power': power,
        'online': fb == null ? null : true,
        'mqtt_feedback': fb,
        'updated_at': a.updatedAt,
      };
    }).toList();

    final builtSchedules = schedules.take(20).map((sc) {
      final cronExpr = sc.cronExpression;
      final human = cronExpr == null ? null : cronToHuman(cronExpr);
      return <String, dynamic>{
        'id': sc.id,
        'schedule_name': sc.name ?? sc.actuatorName ?? 'Schedule',
        'actuator_name': sc.actuatorName,
        'actuator_type': sc.actuatorType,
        'trigger_type': sc.triggerTypeRaw,
        'cron_expression': cronExpr,
        'cron_human': human == null
            ? null
            : {'hour': human.hour, 'minute': human.minute, 'days': human.days},
        'threshold_config': maybeParseJson(sc.raw['threshold_config']),
        'action_payload': maybeParseJson(sc.raw['action_payload']),
        'is_active': sc.isActive,
        'ai_explanation': sc.aiExplanation,
      };
    }).toList();

    String sig;
    try {
      sig = jsonEncode([builtActuators, builtSchedules]);
    } catch (_) {
      sig = '${builtActuators.length}/${builtSchedules.length}';
    }
    if (!force && sig == _lastSig) return;
    _lastSig = sig;

    _snapshot = {
      ..._snapshot,
      'generated_at': DateTime.now().toUtc().toIso8601String(),
      'actuators': builtActuators,
      'schedules': builtSchedules,
    };
    _repo.api.reports.record('control', {
      'control_automation': Map<String, dynamic>.of(_snapshot),
    });
  }

  @override
  Future<void> close() {
    _poll?.cancel();
    _statusTimer?.cancel();
    _tickTimer?.cancel();
    _automationSub?.cancel();
    tick.dispose();
    return super.close();
  }
}

// ── Helpers ports ───────────────────────────────────────────────────────────

/// Web `stripAiArtifacts`: drops `<think>` blocks and code fences.
String stripAiArtifacts(String? text) => (text ?? '')
    .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
    .replaceAll(RegExp(r'<think>[\s\S]*$', caseSensitive: false), '')
    .replaceAll(RegExp(r'```(?:json|markdown|md)?', caseSensitive: false), '')
    .trim();

/// Web parsing of the finished stream: a ```json block, else a `{…}` holding
/// `"machine_schedule"`, else the whole text. Unparseable output becomes the
/// explanation.
({List<Map<String, dynamic>> schedule, String explanation}) parseSuggestion(
  String fullContent,
) {
  try {
    final fenced = RegExp(r'```json\s*([\s\S]*?)```').firstMatch(fullContent);
    String candidate;
    if (fenced != null) {
      final g1 = fenced.group(1) ?? '';
      candidate = g1.isNotEmpty ? g1 : fenced.group(0)!;
    } else {
      final obj = RegExp(
        r'\{[\s\S]*"machine_schedule"[\s\S]*\}',
      ).firstMatch(fullContent);
      candidate = obj != null ? obj.group(0)! : fullContent;
    }
    final parsed = jsonDecode(candidate);
    if (parsed == null) throw const FormatException('null');
    if (parsed is! Map) return (schedule: const [], explanation: '');
    final ms = parsed['machine_schedule'];
    final ex = parsed['explanation'];
    return (
      schedule: ms is List
          ? ms.whereType<Map>().map(asMap).toList()
          : const <Map<String, dynamic>>[],
      explanation: ex is String ? ex : (_truthy(ex) ? '$ex' : ''),
    );
  } catch (_) {
    return (schedule: const [], explanation: fullContent);
  }
}

bool _truthy(dynamic v) {
  if (v == null || v == false) return false;
  if (v is num) return v != 0 && !v.isNaN;
  if (v is String) return v.isNotEmpty;
  return true;
}

String _message(Object e, String fallback) {
  final s = e.toString();
  return s.isEmpty ? fallback : s;
}
