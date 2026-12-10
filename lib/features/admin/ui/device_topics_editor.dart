import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';

/// Port of `components/admin/DeviceTopicsEditor.js`: up to 3 MQTT topics per
/// device, each with a label and the readings the user sees (null = all).
const kMaxTopics = 3;
const _weatherFallback = 'WEATHER_API_FALLBACK';

class TopicRow {
  TopicRow({this.topic = '', this.label = '', this.readings});
  String topic;
  String label;
  List<String>? readings;

  TopicRow copy() => TopicRow(
        topic: topic,
        label: label,
        readings: readings == null ? null : List.of(readings!),
      );
}

class TopicsValue {
  TopicsValue({List<TopicRow>? rows, this.weatherFallback = false})
      : rows = rows ?? [];
  List<TopicRow> rows;
  bool weatherFallback;
}

/// Same keys/labels as the server's READING_LABELS (web DEFAULT_READINGS).
const _defaultReadings = [
  ('Soil_Moisture', 'رطوبة التربة', 'Soil moisture'),
  ('Soil_Temperature', 'حرارة التربة', 'Soil temperature'),
  ('Ambient_Temperature', 'حرارة الجو', 'Air temperature'),
  ('Humidity', 'رطوبة الجو', 'Air humidity'),
  ('Soil_pH', 'حموضة التربة pH', 'Soil pH'),
  ('Nitrogen_Level', 'النيتروجين N', 'Nitrogen (N)'),
  ('Phosphorus_Level', 'الفوسفور P', 'Phosphorus (P)'),
  ('Potassium_Level', 'البوتاسيوم K', 'Potassium (K)'),
  ('Electrochemical_Signal', 'التوصيل الكهربي EC', 'Electrical conductivity (EC)'),
  ('Salinity', 'الملوحة', 'Salinity'),
  ('TDS', 'الأملاح الذائبة TDS', 'TDS'),
  ('Epsilon', 'ثابت العزل', 'Epsilon'),
  ('Light_Intensity', 'شدة الإضاءة', 'Light intensity'),
  ('Chlorophyll_Content', 'الكلوروفيل', 'Chlorophyll'),
];

/// Web `topicsFromDevice(mqttTopics, config)`.
TopicsValue topicsFromDevice(Object? mqttTopics, Map? config) {
  List list = const [];
  try {
    if (mqttTopics is String) {
      final d = jsonDecode(mqttTopics);
      list = d is List ? d : const [];
    } else if (mqttTopics is List) {
      list = mqttTopics;
    }
  } catch (_) {
    list = const [];
  }
  final cfgTopics = (config?['topics'] is Map) ? config!['topics'] as Map : const {};
  final rows = list
      .where((t) => t != null && t != '' && t != _weatherFallback)
      .take(kMaxTopics)
      .map((t) {
    final c = cfgTopics['$t'];
    final label = c is Map ? '${c['label'] ?? ''}' : '';
    final readings = (c is Map && c['readings'] is List)
        ? (c['readings'] as List).map((e) => '$e').toList()
        : null;
    return TopicRow(topic: '$t', label: label, readings: readings);
  }).toList();
  return TopicsValue(rows: rows, weatherFallback: list.contains(_weatherFallback));
}

/// Web `topicsPayload(value, savedConfig)` → `(mqtt_topics, sensor_config)`.
({List<String> mqttTopics, Map<String, dynamic> sensorConfig}) topicsPayload(
  TopicsValue value,
  Map? savedConfig,
) {
  final rows = value.rows.where((r) => r.topic.trim().isNotEmpty).toList();
  final topics = rows.map((r) => r.topic.trim()).toList();
  if (value.weatherFallback) topics.add(_weatherFallback);
  final config = <String, dynamic>{
    'topics': {
      for (final r in rows)
        r.topic.trim(): {
          'label': r.label,
          'readings': (r.readings != null && r.readings!.isNotEmpty) ? r.readings : null,
        },
    },
    'alerts': (savedConfig?['alerts'] is Map) ? savedConfig!['alerts'] : <String, dynamic>{},
    'alerts_enabled': savedConfig?['alerts_enabled'] == false ? false : true,
  };
  return (mqttTopics: topics, sensorConfig: config);
}

class DeviceTopicsEditor extends StatefulWidget {
  const DeviceTopicsEditor({
    super.key,
    required this.value,
    required this.onChanged,
    this.catalog,
  });

  final TopicsValue value;
  final ValueChanged<TopicsValue> onChanged;
  final Map? catalog;

  @override
  State<DeviceTopicsEditor> createState() => _DeviceTopicsEditorState();
}

class _DeviceTopicsEditorState extends State<DeviceTopicsEditor> {
  final _topicCtrls = <TextEditingController>[];
  final _labelCtrls = <TextEditingController>[];

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  @override
  void didUpdateWidget(covariant DeviceTopicsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncControllers();
  }

  void _syncControllers() {
    final rows = widget.value.rows;
    while (_topicCtrls.length > rows.length) {
      _topicCtrls.removeLast().dispose();
      _labelCtrls.removeLast().dispose();
    }
    while (_topicCtrls.length < rows.length) {
      _topicCtrls.add(TextEditingController());
      _labelCtrls.add(TextEditingController());
    }
    for (var i = 0; i < rows.length; i++) {
      if (_topicCtrls[i].text != rows[i].topic) _topicCtrls[i].text = rows[i].topic;
      if (_labelCtrls[i].text != rows[i].label) _labelCtrls[i].text = rows[i].label;
    }
  }

  @override
  void dispose() {
    for (final c in [..._topicCtrls, ..._labelCtrls]) {
      c.dispose();
    }
    super.dispose();
  }

  List<({String key, String ar, String en})> get _known {
    final k = widget.catalog?['known_readings'];
    if (k is List && k.isNotEmpty) {
      return [
        for (final e in k.whereType<Map>())
          (key: '${e['key']}', ar: '${e['ar'] ?? e['key']}', en: '${e['en'] ?? e['key']}'),
      ];
    }
    return [for (final d in _defaultReadings) (key: d.$1, ar: d.$2, en: d.$3)];
  }

  Map<String, dynamic> _liveFor(String topic) {
    final topics = widget.catalog?['topics'];
    if (topics is List) {
      for (final x in topics.whereType<Map>()) {
        if (x['topic'] == topic && x['live'] is Map) {
          return Map<String, dynamic>.from(x['live'] as Map);
        }
      }
    }
    return const {};
  }

  String _labelOf(String key) {
    for (final k in _known) {
      if (k.key == key) return context.isArabic ? k.ar : k.en;
    }
    return key;
  }

  TopicsValue _clone() => TopicsValue(
        rows: widget.value.rows.map((r) => r.copy()).toList(),
        weatherFallback: widget.value.weatherFallback,
      );

  void _setRow(int i, void Function(TopicRow r) patch) {
    final v = _clone();
    patch(v.rows[i]);
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    final rows = widget.value.rows;
    final small = TextStyle(fontSize: 11, color: cs.onSurfaceVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          ar ? 'توبيكات الحساسات (حتى 3)' : 'Sensor topics (up to 3)',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < rows.length; i++) _row(i, rows[i], ar, small, p),
        if (rows.length < kMaxTopics)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
            onPressed: () {
              final v = _clone();
              if (v.rows.length < kMaxTopics) v.rows.add(TopicRow());
              widget.onChanged(v);
            },
            icon: const Icon(Icons.add, size: 16),
            label: Text(ar ? 'إضافة توبيك' : 'Add topic'),
          ),
        const SizedBox(height: 4),
        InkWell(
          onTap: () {
            final v = _clone();
            v.weatherFallback = !v.weatherFallback;
            widget.onChanged(v);
          },
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: widget.value.weatherFallback,
                onChanged: (c) {
                  final v = _clone();
                  v.weatherFallback = c == true;
                  widget.onChanged(v);
                },
              ),
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Icon(Icons.wb_cloudy_outlined, size: 14, color: Colors.lightBlue),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    ar
                        ? 'لو الحساس مش بيبعت حرارة/رطوبة الجو، استخدم بيانات الطقس بدلها'
                        : 'If the device sends no air temperature/humidity, use weather data instead',
                    style: small,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(int i, TopicRow row, bool ar, TextStyle small, AppPalette p) {
    final cs = Theme.of(context).colorScheme;
    final live = _liveFor(row.topic.trim());
    final liveKeys = live.keys.toList();
    final choices = liveKeys.isNotEmpty ? liveKeys : _known.map((k) => k.key).toList();
    final selected = row.readings;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sensors, size: 16, color: p.leaf),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _topicCtrls[i],
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'farm/soil/node1',
                    labelText: '${ar ? 'التوبيك' : 'Topic'} ${i + 1}',
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) {
                    final t = v.trim();
                    if (t != v) _topicCtrls[i].text = t;
                    _setRow(i, (r) => r.topic = t);
                  },
                ),
              ),
              IconButton(
                tooltip: ar ? 'حذف التوبيك' : 'Remove topic',
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                onPressed: () {
                  final v = _clone();
                  v.rows.removeAt(i);
                  widget.onChanged(v);
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _labelCtrls[i],
            maxLength: 60,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              counterText: '',
              hintText: ar ? 'مثال: حساس التربة' : 'e.g. Soil probe',
              labelText: ar ? 'اسم يظهر للمستخدم' : 'Name shown to the user',
              border: const OutlineInputBorder(),
            ),
            onChanged: (v) => _setRow(i, (r) => r.label = v.length > 60 ? v.substring(0, 60) : v),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  ar ? 'القراءات المعروضة من التوبيك ده' : 'Readings shown from this topic',
                  style: small.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              InkWell(
                onTap: () => _setRow(i, (r) => r.readings = selected != null ? null : <String>[]),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: selected == null,
                      onChanged: (_) =>
                          _setRow(i, (r) => r.readings = selected != null ? null : <String>[]),
                    ),
                    Text(ar ? 'عرض كل القراءات' : 'Show every reading', style: small),
                  ],
                ),
              ),
            ],
          ),
          if (selected != null)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final key in choices)
                  FilterChip(
                    selected: selected.contains(key),
                    showCheckmark: false,
                    selectedColor: p.leaf.withValues(alpha: 0.15),
                    side: BorderSide(
                      color: selected.contains(key) ? p.leaf : cs.outlineVariant,
                    ),
                    label: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: _labelOf(key)),
                        if (live.containsKey(key))
                          TextSpan(
                            text: '  ${live[key]}',
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                      ]),
                      style: const TextStyle(fontSize: 11),
                    ),
                    onSelected: (_) => _setRow(i, (r) {
                      final base = List<String>.of(r.readings ?? const []);
                      if (base.contains(key)) {
                        base.remove(key);
                      } else {
                        base.add(key);
                      }
                      // web: next.length ? next : null
                      r.readings = base.isNotEmpty ? base : null;
                    }),
                  ),
              ],
            ),
          if (row.topic.isNotEmpty && liveKeys.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                ar
                    ? 'لسه مفيش قراءات وصلت من التوبيك ده.'
                    : 'No readings have arrived on this topic yet.',
                style: small,
              ),
            ),
        ],
      ),
    );
  }
}
