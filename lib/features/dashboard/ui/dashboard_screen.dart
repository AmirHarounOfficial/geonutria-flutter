import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/context/farm_context.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/secure_session.dart';
import '../../../core/widgets/diagnostics_panel.dart';
import '../../../core/widgets/global_context_bar.dart';
import '../bloc/iot_cubit.dart';
import '../data/iot_models.dart';
import '../data/iot_repository.dart';
import '../data/sensor_defs.dart';
import 'widgets/history_chart.dart';
import 'widgets/iot_map.dart';
import 'widgets/macro_weather_chart.dart';
import 'widgets/sensor_card.dart';

/// IoT dashboard tab: port of web `views/IoTView.js`.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with WidgetsBindingObserver {
  late final IotRepository _repo;
  late final IotCubit _cubit;
  Timer? _poll;
  bool _started = false;
  bool _shown = true;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    _repo = IotRepository(context.read<ApiClient>());
    _cubit = IotCubit(_repo, context.read<SecureSession>());
    WidgetsBinding.instance.addObserver(this);
    // Live readings: a free snapshot every 10 s, only while this screen is
    // shown, the app is in the foreground, mode is live and a device is
    // selected (web IoTView L399-422).
    _poll = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted || !_shown || !_appResumed) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _cubit.pollLive();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Hidden tabs of the shell's IndexedStack report not visible / tickers off.
    _shown = TickerMode.valuesOf(context).enabled && Visibility.of(context);
    final lang = context.isArabic ? 'ar' : 'en';
    if (!_started) {
      _started = true;
      _cubit.lang = lang;
      _cubit.loadDevices();
    } else {
      _cubit.setLang(lang);
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      child: BlocBuilder<IotCubit, IotState>(
        builder: (context, s) {
          if (s.loading && s.data == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(width: 56, height: 56, child: CircularProgressIndicator(color: Color(0xFF10B981))),
                  const SizedBox(height: 16),
                  Text(context.wt('iot.connecting'), style: const TextStyle(color: Color(0xFF34D399))),
                ],
              ),
            );
          }
          return _body(context, s);
        },
      ),
    );
  }

  Future<void> _runAction(IotState s) async {
    final ctx = context.read<FarmContextCubit>().state.asRequestContext;
    if (s.isManual) {
      final ok = await _cubit.submitManual();
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to submit manual diagnosis')));
      }
      if (!mounted) return;
      _cubit.runRag(ctx);
    } else {
      unawaited(_cubit.fetchData(s.selected?.id));
      _cubit.runRag(ctx);
    }
  }

  Widget _body(BuildContext context, IotState s) {
    final live = !s.isManual;
    final active = _activeSensors(s);
    final noDevices = s.hasCheckedDevices && s.devices.isEmpty && live;
    final awaiting = !noDevices && s.selected == null && live;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        if (!s.loading && s.data == null && s.isManual) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFEAB308).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                context.wt('iot.telemetryOffline'),
                style: const TextStyle(color: Color(0xFFA16207), fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _controls(context, s),
        const SizedBox(height: 12),
        const GlobalContextBar(),
        const SizedBox(height: 12),
        if (noDevices)
          const _NoDevices()
        else if (awaiting)
          const _AwaitingSelection()
        else ...[
          if (s.showDiagnostics) ...[
            DiagnosticsPanel(
              isStreaming: s.ragStreaming,
              streamContent: s.ragContent,
              thinkingContent: s.ragThinking,
              isThinking: s.ragIsThinking,
              isComplete: s.ragComplete,
              hasError: s.ragError,
              errorMessage: s.ragErrorMsg,
              onRetry: () => _cubit.runRag(context.read<FarmContextCubit>().state.asRequestContext),
              onNewAnalysis: _cubit.newAnalysis,
            ),
            const SizedBox(height: 16),
          ],
          SizedBox(
            height: 360,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: active.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (context, i) {
                final (sensor, val) = active[i];
                return SizedBox(
                  width: 260,
                  child: SensorCard(
                    key: ValueKey('card-${sensor.key}'),
                    sensor: sensor,
                    manual: s.isManual,
                    displayVal: val,
                    manualInput: s.manualInputs[sensor.key] ?? '',
                    isLive: live && sensor.key == 'Soil_Moisture' && val != 0,
                    onManualChange: (v) => _cubit.setManual(sensor.key, v),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          _WeatherSection(state: s),
          const SizedBox(height: 24),
          _historySection(context, s, active),
          if (s.selected != null) ...[
            const SizedBox(height: 24),
            MacroWeatherChart(deviceId: s.selected!.id, repo: _repo, onLoaded: _cubit.recommitWeather),
          ],
          const SizedBox(height: 24),
          IoTMap(devices: s.devices),
        ],
      ],
    );
  }

  /// Web `activeSensors`: value per sensor, then the visibility rules.
  List<(SensorDef, double?)> _activeSensors(IotState s) {
    final out = <(SensorDef, double?)>[];
    for (final sensor in allSensors) {
      double? v;
      var fromHistory = false;
      if (s.isManual) {
        final raw = (s.manualInputs[sensor.key] ?? '').trim();
        v = raw.isEmpty ? 0 : (double.tryParse(raw) ?? double.nan);
      } else if (s.data != null) {
        v = toD(s.data!.sensors[sensor.key]) ?? 0;
      } else {
        v = s.history.isNotEmpty ? s.history.last[sensor.historyKey] : 0;
        fromHistory = true;
      }
      if (!fromHistory && sensor.divideBy != null && v != null && v != 0 && !v.isNaN) {
        v = round2(v / sensor.divideBy!);
      } else if (fromHistory && v != null) {
        v = round2(v);
      }

      bool keep;
      if (s.isManual) {
        keep = true;
      } else if (s.data != null && s.data!.visibleKeys != null) {
        keep = s.data!.visibleKeys!.contains(sensor.key) && !(v == 0 && zeroMeansAbsent.contains(sensor.key));
      } else {
        keep = v != null && v != 0;
      }
      if (keep) out.add((sensor, v));
    }
    return out;
  }

  String _freshness(BuildContext context, int? lastSeen) {
    final ar = context.isArabic;
    if (lastSeen == null) return ar ? 'لم تصل قراءات مباشرة بعد' : 'No live readings yet';
    final ago = lastSeen < 60
        ? (ar ? '$lastSeen ث' : '${lastSeen}s')
        : lastSeen < 3600
        ? (ar ? '${lastSeen ~/ 60} د' : '${lastSeen ~/ 60}m')
        : (ar ? '${lastSeen ~/ 3600} س' : '${lastSeen ~/ 3600}h');
    return ar ? 'مباشر · آخر قراءة منذ $ago' : 'Live · last reading $ago ago';
  }

  Widget _controls(BuildContext context, IotState s) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final live = !s.isManual;
    final busy = s.isManual ? s.manualLoading : (s.loading || s.ragStreaming);
    final spinning = s.isManual ? s.manualLoading : s.loading;
    final label = s.isManual
        ? (s.manualLoading ? context.wt('iot.processing') : context.wt('iot.runAnalysis'))
        : (s.loading ? context.wt('iot.scanning') : context.wt('iot.runDeepAnalysis'));

    Widget segment(DataMode m, String text) {
      final on = s.mode == m;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _cubit.setMode(m),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              constraints: const BoxConstraints(minHeight: 40),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: on ? p.leaf : null, borderRadius: BorderRadius.circular(10)),
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: on ? Colors.white : Colors.grey.shade500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final devices = <int, Device>{for (final d in s.devices) d.id: d};
    final selectedId = s.selected != null && devices.containsKey(s.selected!.id) ? s.selected!.id : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              segment(DataMode.live, context.wt('iot.liveConnect')),
              segment(DataMode.manual, context.wt('iot.manualEntry')),
            ],
          ),
        ),
        if (live) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: ValueKey('dev-$selectedId-${devices.length}'),
            initialValue: selectedId,
            isExpanded: true,
            hint: Text(context.wt('iot.selectDevice')),
            decoration: const InputDecoration(isDense: true),
            items: [
              for (final d in devices.values)
                DropdownMenuItem(value: d.id, child: Text(d.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              if (v != null) _cubit.selectDevice(v);
            },
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            if (s.selected != null && live) ...[
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.leaf,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _cubit.syncNow,
                  icon: const Icon(Icons.sync, size: 16),
                  label: Text(context.wt('iot.syncNow'), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: p.accent.withValues(alpha: 0.7),
                  disabledForegroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: busy ? null : () => _runAction(s),
                icon: spinning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.smart_toy_outlined, size: 18),
                label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
        if (s.selected != null && live && s.data != null) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                _FreshDot(fresh: (s.data!.lastSeenSeconds ?? 1 << 30) < 120),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _freshness(context, s.data!.lastSeenSeconds),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurface.withValues(alpha: 0.7)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _historySection(BuildContext context, IotState s, List<(SensorDef, double?)> active) {
    final scheme = Theme.of(context).colorScheme;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.monitor_heart_outlined, color: p.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(context.wt('iot.historicalTelem'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            DropdownButton<String>(
              value: s.historyInterval,
              borderRadius: BorderRadius.circular(12),
              underline: const SizedBox.shrink(),
              items: [
                for (final iv in IotState.historyIntervals)
                  DropdownMenuItem(
                    value: iv,
                    child: Text(context.wt(iv == 'Live' ? 'iot.liveRaw' : 'iot.${iv.toLowerCase()}')),
                  ),
              ],
              onChanged: (v) {
                if (v != null) _cubit.setHistoryInterval(v);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 230,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: active.length,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (context, i) {
              final sensor = active[i].$1;
              final color = Color(sensorThemeColors[sensor.key] ?? 0xFFC47A2C);
              return Container(
                width: 280,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            sensorLabel(context, sensor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                          ),
                        ),
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                          child: Icon(sensorIcon(sensor.key), size: 16, color: color),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: s.loadingHistory
                          ? Center(
                              child: Text(
                                context.wt('iot.scanningArray'),
                                style: TextStyle(color: p.leaf, fontWeight: FontWeight.w500, fontSize: 13),
                              ),
                            )
                          : s.history.isNotEmpty
                          ? SensorHistoryChart(
                              sensor: sensor,
                              rows: s.history,
                              interval: s.historyInterval,
                              arabic: context.isArabic,
                            )
                          : Center(
                              child: Text(
                                context.wt('iot.noHistory'),
                                style: TextStyle(color: Colors.grey.shade500, fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FreshDot extends StatefulWidget {
  const _FreshDot({required this.fresh});
  final bool fresh;

  @override
  State<_FreshDot> createState() => _FreshDotState();
}

class _FreshDotState extends State<_FreshDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: widget.fresh ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
        shape: BoxShape.circle,
      ),
    );
    if (!widget.fresh) return dot;
    return FadeTransition(opacity: Tween(begin: 0.5, end: 1.0).animate(_c), child: dot);
  }
}

class _NoDevices extends StatelessWidget {
  const _NoDevices();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.onSurface.withValues(alpha: 0.05), Colors.transparent],
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.2), shape: BoxShape.circle),
              child: Icon(Icons.monitor_heart_outlined, color: p.accent, size: 32),
            ),
            const SizedBox(height: 16),
            Text(
              context.wt('iot.hardwareIntegrationReq'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(
              context.wt('iot.noRegisteredSensors'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: scheme.onSurface.withValues(alpha: 0.7)),
            ),
          ],
        ),
      ),
    );
  }
}

class _AwaitingSelection extends StatelessWidget {
  const _AwaitingSelection();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 16),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: scheme.onSurface.withValues(alpha: 0.2), width: 2),
            ),
            child: Icon(Icons.location_on_outlined, size: 32, color: scheme.onSurface.withValues(alpha: 0.55)),
          ),
          const SizedBox(height: 24),
          Text(
            context.wt('iot.awaitingNodeSelection'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: scheme.onSurface.withValues(alpha: 0.8)),
          ),
          const SizedBox(height: 8),
          Text(
            context.wt('iot.selectNodeDesc'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: scheme.onSurface.withValues(alpha: 0.6)),
          ),
        ],
      ),
    );
  }
}

/// Macro weather cards (Open-Meteo `current` + Nominatim place name).
class _WeatherSection extends StatelessWidget {
  const _WeatherSection({required this.state});
  final IotState state;

  String _unit(BuildContext context, String key, String fallback) {
    final v = context.wt('common.units.$key');
    return v == key ? fallback : v;
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final w = s.weather;
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final items = [
      (context.wt('iot.ambientTemp'), w?.temperature, _unit(context, 'celsius', '°C'), Icons.thermostat, const Color(0xFFF97316)),
      (context.wt('dashboard.hum'), w?.humidity, _unit(context, 'percent', '%'), Icons.water_drop_outlined, const Color(0xFF3B82F6)),
      (context.wt('iot.rainfall'), w?.precipitation, _unit(context, 'mm', 'mm'), Icons.grain, const Color(0xFF06B6D4)),
      (context.wt('iot.cloudCover'), w?.clouds, _unit(context, 'percent', '%'), Icons.cloud_outlined, const Color(0xFF64748B)),
      (context.wt('iot.windSpeed'), w?.wind, _unit(context, 'km_h', 'km/h'), Icons.air, const Color(0xFF14B8A6)),
      (context.wt('iot.solarRad'), w?.solar, _unit(context, 'W_m2', 'W/m²'), Icons.wb_sunny_outlined, const Color(0xFFF59E0B)),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.onSurface.withValues(alpha: 0.04), scheme.onSurface.withValues(alpha: 0.08)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.wb_sunny, color: Color(0xFFF59E0B), size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(context.wt('iot.macroWeather'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.location_on_outlined, size: 14, color: p.accent),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            s.loadingWeather
                                ? context.wt('iot.resolvingLoc')
                                : ((w?.locationName?.isNotEmpty ?? false) ? w!.locationName! : context.wt('iot.locationNone')),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.grey.shade600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (s.loadingWeather)
                SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.leaf)),
            ],
          ),
          const SizedBox(height: 16),
          if (w == null && !s.loadingWeather)
            Opacity(
              opacity: 0.4,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    const Icon(Icons.cloud_outlined, size: 48),
                    const SizedBox(height: 8),
                    Text(
                      context.wt('iot.awaitingNode').toUpperCase(),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 1),
                    ),
                  ],
                ),
              ),
            )
          else
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.45,
              children: [
                for (final (label, val, unit, icon, color) in items)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: dark ? const Color(0x990F172A) : Colors.white.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(icon, size: 16, color: color),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                label.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey.shade500, letterSpacing: 1),
                              ),
                            ),
                          ],
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                s.loadingWeather || val == null ? '--' : formatNum(val),
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -1,
                                  color: dark ? color : scheme.onSurface,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(unit, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey.shade500)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
