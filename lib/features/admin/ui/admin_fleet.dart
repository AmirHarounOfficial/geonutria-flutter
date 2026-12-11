import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';
import '../data/admin_repository.dart';
import 'admin_common.dart';
import 'device_topics_editor.dart';

const _esriUrl =
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';

/// Web `getMarkerIcon(id)` colours.
Color adminMarkerColor(Object? id) {
  const colors = [
    Color(0xFFEF4444), Color(0xFF3B82F6), Color(0xFF10B981),
    Color(0xFFF59E0B), Color(0xFF8B5CF6), Color(0xFFEC4899),
  ];
  final n = (id is num) ? id.toInt() : int.tryParse('${id ?? 0}') ?? 0;
  return colors[n % colors.length];
}

class AdminDot extends StatelessWidget {
  const AdminDot({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 5)],
        ),
      );
}

double? _toDouble(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

/// Web `AdminIoTMapView`: device fleet map, editor and history chart.
class AdminFleetView extends StatefulWidget {
  const AdminFleetView({super.key});

  @override
  State<AdminFleetView> createState() => _AdminFleetViewState();
}

class _AdminFleetViewState extends State<AdminFleetView> {
  List<Json> _devices = const [];
  List<Json> _allUsers = const [];
  Json? _selected;
  List<Map> _history = const [];
  bool _refreshing = false;

  bool _editing = false;
  final _name = TextEditingController();
  final _location = TextEditingController();
  final _farmId = TextEditingController(text: '1');
  double _lat = 30.095;
  double _lng = 31.315;
  List<int> _userIds = [];
  TopicsValue _topics = TopicsValue();
  bool _testing = false;
  List<Map>? _testResults;
  Json? _catalog;
  int _editSeq = 0;

  AdminRepository get _repo => context.read<AdminRepository>();

  @override
  void initState() {
    super.initState();
    _fetchDevices();
  }

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    _farmId.dispose();
    super.dispose();
  }

  Future<void> _fetchDevices() async {
    setState(() => _refreshing = true);
    try {
      final data = await _repo.devices();
      if (mounted) setState(() => _devices = data);
      final users = await _repo.users();
      if (mounted) setState(() => _allUsers = users);
    } catch (e) {
      debugPrint('admin fleet: $e');
    }
    if (mounted) setState(() => _refreshing = false);
  }

  Future<void> _fetchHistory(int deviceId) async {
    try {
      final data = await _repo.iotHistory(deviceId);
      if (data['status'] == 'success' && data['data'] is List) {
        final list = (data['data'] as List).whereType<Map>().toList().reversed.toList();
        if (mounted) setState(() => _history = list);
      }
    } catch (e) {
      debugPrint('admin history: $e');
    }
  }

  Future<void> _testMqtt() async {
    setState(() {
      _testing = true;
      _testResults = null;
    });
    try {
      final res = await _repo.testMqtt(
        _topics.rows.map((r) => r.topic).where((t) => t.isNotEmpty).toList(),
      );
      if (!mounted) return;
      if (res['status'] == 'success') {
        final results = (res['results'] is List)
            ? (res['results'] as List).whereType<Map>().toList()
            : <Map>[];
        setState(() => _testResults = results.isNotEmpty
            ? results
            : [
                {'topic': 'Connected', 'payload': 'No payloads arrived in 2.5s window.'},
              ]);
      } else {
        await adminAlert(context, '${res['message'] ?? 'Failed to connect to broker'}');
      }
    } catch (e) {
      if (mounted) await adminAlert(context, 'Execution error during connection test');
    }
    if (mounted) setState(() => _testing = false);
  }

  Future<void> _save() async {
    final ar = context.isArabic;
    try {
      final payloadParts = topicsPayload(_topics, _catalog?['config'] as Map?);
      final payload = <String, dynamic>{
        'admin_id': _repo.adminId,
        'user_ids': _userIds,
        'farm_id': jsParseIntOrNull(_farmId.text),
        'device_name': _name.text,
        'installed_location': _location.text,
        'latitude': _lat,
        'longitude': _lng,
        'mqtt_topics': payloadParts.mqttTopics,
        'sensor_config': payloadParts.sensorConfig,
      };
      final id = (_selected?['id'] as num?)?.toInt();
      if (id != null) {
        await _repo.updateDevice(id, payload);
      } else {
        await _repo.createDevice(payload);
      }
      if (!mounted) return;
      setState(() {
        _editing = false;
        _selected = null;
      });
      _fetchDevices();
    } catch (e) {
      if (mounted) {
        await adminAlert(context, '${ar ? 'تعذر حفظ الجهاز: ' : 'Failed to save device: '}$e');
      }
    }
  }

  Future<void> _delete(int id) async {
    final ar = context.isArabic;
    if (!await adminConfirm(context, ar ? 'حذف الجهاز نهائياً؟' : 'Delete this device entirely?')) {
      return;
    }
    try {
      await _repo.deleteDevice(id);
      if (!mounted) return;
      setState(() {
        _selected = null;
        _editing = false;
      });
      _fetchDevices();
    } catch (e) {
      if (mounted) await adminAlert(context, 'Failed to delete');
    }
  }

  void _startEdit([Json? dev]) {
    final seq = ++_editSeq;
    setState(() {
      _testResults = null;
      _catalog = null;
      if (dev != null) {
        _selected = dev;
        _name.text = '${dev['device_name'] ?? ''}';
        _location.text = '${dev['installed_location'] ?? ''}';
        final lat = _toDouble(dev['latitude']);
        final lng = _toDouble(dev['longitude']);
        _lat = (lat == null || lat == 0) ? 30.095 : lat;
        _lng = (lng == null || lng == 0) ? 31.315 : lng;
        _topics = topicsFromDevice(dev['mqtt_topics'], null);
        final assigned = dev['assigned_user_ids'];
        _userIds = assigned is List
            ? assigned.map((e) => e is num ? e.toInt() : int.tryParse('$e')).whereType<int>().toList()
            : [((dev['user_id'] as num?)?.toInt() ?? 1)];
        _farmId.text = '${(dev['farm_id'] == null || dev['farm_id'] == 0) ? 1 : dev['farm_id']}';
      } else {
        _selected = null;
        _name.text = context.isArabic ? 'جهاز جديد' : 'New Node';
        _location.text = '';
        _lat = 30.095;
        _lng = 31.315;
        _topics = TopicsValue(rows: [TopicRow()]);
        _userIds = [1];
        _farmId.text = '1';
      }
      _editing = true;
    });
    final id = (dev?['id'] as num?)?.toInt();
    if (dev != null && id != null) {
      // Saved labels/readings and what each topic is sending right now.
      _repo.deviceReadings(id).then((cat) {
        if (!mounted || seq != _editSeq) return;
        setState(() {
          _catalog = cat;
          _topics = topicsFromDevice(dev['mqtt_topics'], cat['config'] as Map?);
        });
      }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminHeading(ar ? 'إدارة أجهزة الحساسات' : 'Device Fleet Editor'),
              Text(
                ar
                    ? 'أضف الأجهزة على الخريطة، اربطها بالمستخدمين، وعدّل التوبيكات والقراءات.'
                    : 'Map new devices, link users, and edit topics and readings.',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: p.leaf),
                      onPressed: () => _startEdit(),
                      child: Text('+ ${ar ? 'إضافة جهاز' : 'Add Device'}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AdminRefreshButton(onPressed: _fetchDevices, busy: _refreshing),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: 300, child: _map(ar)),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_editing)
                _editor(ar)
              else if (_selected != null)
                _info(ar)
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      Icon(Icons.map_outlined, size: 48, color: cs.outlineVariant),
                      const SizedBox(height: 12),
                      Text(
                        ar ? 'اختر جهازاً من الخريطة لعرض بياناته.' : 'Select a node on the map to view data.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _map(bool ar) {
    final p = context.palette;
    final markers = <Marker>[];
    for (final d in _devices) {
      final lat = _toDouble(d['latitude']);
      final lng = _toDouble(d['longitude']);
      if (lat == null || lng == null || lat == 0 || lng == 0) continue;
      final label = '${(d['device_name'] ?? '').toString().isNotEmpty ? d['device_name'] : 'Device #${d['id']}'}';
      markers.add(Marker(
        point: LatLng(lat, lng),
        width: 140,
        height: 44,
        alignment: Alignment.topCenter,
        child: GestureDetector(
          onTap: () {
            if (!_editing) {
              setState(() {
                _selected = d;
                _history = const [];
              });
              final id = (d['id'] as num?)?.toInt();
              if (id != null) _fetchHistory(id);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The permanent device label the web intended (spec §12.1).
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: p.leaf,
                  shadows: const [Shadow(color: Colors.black, blurRadius: 3)],
                ),
              ),
              const SizedBox(height: 4),
              AdminDot(color: adminMarkerColor(d['id'])),
            ],
          ),
        ),
      ));
    }
    if (_editing) {
      markers.add(Marker(
        point: LatLng(_lat, _lng),
        width: 36,
        height: 36,
        alignment: Alignment.topCenter,
        child: Opacity(
          opacity: 0.6,
          child: Icon(Icons.location_on, size: 36, color: p.accent),
        ),
      ));
    }
    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: const LatLng(26.8206, 30.8025),
            initialZoom: 6,
            onTap: (_, latlng) {
              if (_editing) {
                setState(() {
                  _lat = latlng.latitude;
                  _lng = latlng.longitude;
                });
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate: _esriUrl,
              userAgentPackageName: 'ai.geonutria.app',
              maxZoom: 19,
            ),
            MarkerLayer(markers: markers),
          ],
        ),
        if (_editing)
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.leaf),
                  ),
                  child: Text(
                    ar ? 'اضغط على الخريطة لتحديد مكان الجهاز.' : 'Click anywhere on the map to drop the device pin.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _info(bool ar) {
    final d = _selected!;
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    Widget kv(String k, Object? v) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Expanded(child: Text(k)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Text(
                  '${v ?? ''}',
                  style: TextStyle(fontFamily: 'monospace', color: p.leaf),
                ),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Web marker popup: name, location, Edit.
        AdminCard(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${(d['device_name'] ?? '').toString().isNotEmpty ? d['device_name'] : 'Device #${d['id']}'}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if ((d['installed_location'] ?? '').toString().isNotEmpty)
                      Text('${d['installed_location']}'),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: p.leaf),
                onPressed: () => _startEdit(d),
                child: Text(ar ? 'تعديل' : 'Edit'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '${ar ? 'قراءات: ' : 'Reading: '}${d['device_name'] ?? ''}',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Container(
          height: 220,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: _history.isNotEmpty
              ? _chart()
              : Center(
                  child: Text(
                    ar ? 'لا توجد بيانات سابقة' : 'No Historical Data',
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        AdminCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ar ? 'الربط' : 'ASSIGNMENT LINK',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const Divider(),
              kv(ar ? 'رقم المستخدم:' : 'Bound to User ID:', d['user_id']),
              kv(ar ? 'رقم المزرعة:' : 'Bound to Farm ID:', d['farm_id']),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chart() {
    List<FlSpot> spots(String key) {
      final out = <FlSpot>[];
      for (var i = 0; i < _history.length; i++) {
        final v = _toDouble(_history[i][key]);
        if (v != null) out.add(FlSpot(i.toDouble(), v));
      }
      return out;
    }

    LineChartBarData line(String key, Color c) => LineChartBarData(
          spots: spots(key),
          isCurved: true,
          color: c,
          barWidth: 2,
          dotData: const FlDotData(show: false),
        );

    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: true),
        borderData: FlBorderData(show: false),
        titlesData: const FlTitlesData(
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 36)),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (items) => [
              for (final it in items)
                LineTooltipItem(
                  '${it.barIndex == 0 ? 'temperature' : 'humidity'} : ${it.y}',
                  TextStyle(color: it.bar.color, fontSize: 12),
                ),
            ],
          ),
        ),
        lineBarsData: [
          line('temperature', const Color(0xFFEF4444)),
          line('humidity', const Color(0xFF3B82F6)),
        ],
      ),
    );
  }

  Widget _editor(bool ar) {
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _selected != null
              ? (ar ? 'تعديل الجهاز' : 'Edit Device')
              : (ar ? 'إضافة جهاز جديد' : 'Deploy New Device'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const Divider(height: 20),
        AdminField(label: ar ? 'اسم الجهاز' : 'NAME', controller: _name),
        const SizedBox(height: 12),
        AdminField(label: ar ? 'مكان التركيب' : 'LOCATION', controller: _location),
        const SizedBox(height: 12),
        AdminLabel(ar ? 'المستخدمون المرتبطون' : 'TARGET USER IDS'),
        Container(
          constraints: const BoxConstraints(maxHeight: 140),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final u in _allUsers)
                  if (u['id'] is num)
                    FilterChip(
                      label: Text(
                        '${u['id']} - ${u['name'] ?? ''}',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                      selected: _userIds.contains((u['id'] as num).toInt()),
                      onSelected: (on) => setState(() {
                        final id = (u['id'] as num).toInt();
                        _userIds = List.of(_userIds);
                        on ? _userIds.add(id) : _userIds.remove(id);
                      }),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        AdminField(
          label: ar ? 'رقم المزرعة' : 'TARGET FARM ID',
          controller: _farmId,
          keyboardType: TextInputType.number,
          monospace: true,
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _readOnly(ar ? 'خط العرض' : 'LAT', _lat)),
            const SizedBox(width: 8),
            Expanded(child: _readOnly(ar ? 'خط الطول' : 'LNG', _lng)),
          ],
        ),
        const SizedBox(height: 12),
        DeviceTopicsEditor(
          value: _topics,
          catalog: _catalog,
          onChanged: (v) => setState(() => _topics = v),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: cs.inverseSurface),
          onPressed: _testing ? null : _testMqtt,
          icon: _testing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.show_chart, size: 16),
          label: Text(ar ? 'اختبار الاتصال' : 'Test Connection'),
        ),
        if (_testResults != null)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(maxHeight: 160),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final tr in _testResults!)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: SelectableText.rich(
                        TextSpan(children: [
                          TextSpan(text: '${tr['topic']}\n', style: TextStyle(color: p.leaf)),
                          TextSpan(text: '${tr['payload']}'),
                        ]),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const Divider(height: 28),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: p.leaf),
          onPressed: _save,
          icon: const Icon(Icons.save_outlined),
          label: Text(ar ? 'حفظ إعدادات الجهاز' : 'Save Device Configuration'),
        ),
        if (_selected != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: BorderSide(color: Colors.red.withValues(alpha: 0.5)),
            ),
            onPressed: () {
              final id = (_selected!['id'] as num?)?.toInt();
              if (id != null) _delete(id);
            },
            icon: const Icon(Icons.delete_outline),
            label: Text(ar ? 'حذف الجهاز' : 'Purge Device'),
          ),
        ],
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => setState(() => _editing = false),
          child: Text(ar ? 'إلغاء' : 'Cancel'),
        ),
      ],
    );
  }

  Widget _readOnly(String label, double v) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdminLabel(label),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Text(
            '$v',
            textDirection: TextDirection.ltr,
            style: TextStyle(fontFamily: 'monospace', color: cs.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
