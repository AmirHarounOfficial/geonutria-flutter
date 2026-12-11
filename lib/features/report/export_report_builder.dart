import 'package:flutter/foundation.dart';

import '../../core/localization/web_t.dart';
import '../../core/utils/image_guards.dart';

/// Pure parts of the web `components/ExportReportModal.js` `generatePdfBlob`
/// and `utils/imageGuards.js` `enforceImageBudget`, kept free of widgets so
/// they can be unit-tested.

/// Section ids in the web order.
const exportSectionIds = [
  'iot', 'weather', 'history', 'device_map', 'leaf', 'soil', 'crop', 'yield',
  'advanced_ai', 'satellite', 'accounting', 'control', 'consultant',
];

/// `options.include_*` key per section id.
const exportOptionKeys = {
  'iot': 'include_iot',
  'weather': 'include_weather',
  'history': 'include_history',
  'device_map': 'include_device_map',
  'leaf': 'include_leaf_ai',
  'soil': 'include_soil_ai',
  'crop': 'include_crop_ai',
  'yield': 'include_yield_ai',
  'advanced_ai': 'include_advanced_ai',
  'satellite': 'include_satellite',
  'accounting': 'include_accounting',
  'control': 'include_control',
  'consultant': 'include_consultant',
};

bool _nonEmptyMap(dynamic v) => v is Map && v.isNotEmpty;
bool _nonEmptyList(dynamic v) => v is List && v.isNotEmpty;
double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

/// The web `hasIot … hasConsultant` gates: a module that ran (and did not
/// fail) or that left data behind.
Map<String, bool> exportHasData(Map<String, dynamic> data) {
  final runs = data['module_runs'];
  bool ran(String id) {
    final r = runs is Map ? runs[id] : null;
    return r is Map && r['ran'] == true && r['ok'] != false;
  }

  final leaf = data['leaf_diagnosis'];
  final soil = data['soil_classification'];
  final yieldPred = data['yield_prediction'];
  final adv = data['advanced_ai'];
  final hist = data['iot_history'];
  final acc = data['accounting_summary'];
  final ctrl = data['control_automation'];
  return {
    'iot': ran('iot') || _nonEmptyMap(data['iot_data']),
    'weather': ran('weather') || _nonEmptyMap(data['weather_data']),
    'history': ran('history') || (hist is Map && _nonEmptyList(hist['points'])),
    'device_map': ran('device_map') || _nonEmptyList(data['device_imagery']),
    'leaf': ran('leaf') || (leaf is Map && '${leaf['diagnosis'] ?? ''}'.isNotEmpty),
    'soil': ran('soil') || (soil is Map && '${soil['soil_type'] ?? ''}'.isNotEmpty),
    'crop': ran('crop') || _nonEmptyList(data['crop_recommendations']),
    'yield': ran('yield') || (yieldPred is Map && yieldPred['predicted_yield_kg_per_ha'] is num),
    'advanced_ai': ran('advanced_ai') || (adv is Map && _nonEmptyList(adv['turns'])),
    'satellite': ran('satellite') || _nonEmptyMap(data['satellite_data']),
    'accounting': ran('accounting') ||
        (acc is Map && (_num(acc['total_revenue']) > 0 || _num(acc['total_expenses']) > 0)),
    'control': ran('control') ||
        (ctrl is Map && (_nonEmptyList(ctrl['actuators']) || _nonEmptyList(ctrl['schedules']))),
    'consultant': ran('consultant') || '${data['ai_consultant_text'] ?? ''}'.isNotEmpty,
  };
}

const _structurallyDead = {'Light_Intensity', 'Chlorophyll_Content', 'Chlorophyll'};
const _zeroMeansAbsent = {
  'Soil_pH', 'Electrochemical_Signal', 'Soil_Salinity', 'Salinity', 'TDS', 'Epsilon',
  'Ambient_Temperature', 'Humidity',
};

/// Web `sanitizeIotData`.
Map<String, num> sanitizeIotData(dynamic raw) {
  final out = <String, num>{};
  if (raw is! Map) return out;
  raw.forEach((k, v) {
    final key = k == 'Electrochemical_Signal' ? 'Soil_Salinity' : '$k';
    if (_structurallyDead.contains(key) || v == null) return;
    final n = v is num ? v : (v is bool ? (v ? 1 : 0) : num.tryParse('$v'.trim()));
    if (n == null || !n.isFinite) return;
    if (n == 0 && _zeroMeansAbsent.contains(key)) return;
    out[key] = n;
  });
  return out;
}

/// Web `dataUrlBytes` (0 for anything that is not a data URI).
int webDataUrlBytes(dynamic v) {
  if (v is! String) return 0;
  final comma = v.indexOf(',');
  if (comma == -1) return 0;
  final b64 = v.substring(comma + 1);
  if (b64.isEmpty) return 0;
  final padding = b64.endsWith('==') ? 2 : (b64.endsWith('=') ? 1 : 0);
  final n = (b64.length * 3 / 4).floor() - padding;
  return n < 0 ? 0 : n;
}

int _totalImageBytes(Map<String, dynamic> p) {
  var total = 0;
  final sat = p['satellite_data'];
  if (sat is Map) {
    for (final v in sat.values) {
      total += webDataUrlBytes(v is Map ? v['map'] : null);
    }
  }
  final dev = p['device_imagery'];
  if (dev is List) {
    for (final d in dev) {
      total += webDataUrlBytes(d is Map ? d['image_base64'] : null);
    }
  }
  final adv = p['advanced_ai'];
  final atts = adv is Map ? adv['attachments'] : null;
  if (atts is List) {
    for (final a in atts) {
      total += webDataUrlBytes(a is String ? a : (a is Map ? a['image_base64'] : null));
    }
  }
  total += webDataUrlBytes(p['leaf_input_image_base64']);
  total += webDataUrlBytes(p['soil_input_image_base64']);
  return total;
}

/// Web `enforceImageBudget`: drops images, least valuable first, until the
/// payload's decoded image bytes are ≤ [maxBytes]. Never drops the leaf
/// photo, the soil photo, the current RGB tile or the first device map.
({Map<String, dynamic> payload, List<String> dropped}) enforceImageBudget(
  Map<String, dynamic> payload, {
  int maxBytes = maxTotalImageBytes,
}) {
  final dropped = <String>[];
  final next = Map<String, dynamic>.from(payload);
  final sat = Map<String, dynamic>.from(payload['satellite_data'] is Map ? payload['satellite_data'] as Map : const {});
  next['satellite_data'] = sat;
  final dev = payload['device_imagery'] is List ? List<dynamic>.from(payload['device_imagery'] as List) : <dynamic>[];
  next['device_imagery'] = dev;
  List<dynamic> atts = const [];
  if (payload['advanced_ai'] is Map) {
    final adv = Map<String, dynamic>.from(payload['advanced_ai'] as Map);
    if (adv['attachments'] is List) {
      atts = List<dynamic>.from(adv['attachments'] as List);
      adv['attachments'] = atts;
    }
    next['advanced_ai'] = adv;
  }

  bool isRgb(String k) => k.endsWith('_rgb') || k == 'rgb';
  final keys = sat.keys.toList();
  final queue = <(String, Object)>[
    for (final k in keys.where((k) => k.startsWith('old_') && !isRgb(k))) ('sat', k),
    for (var i = 1; i < dev.length; i++) ('device', i),
    for (var i = 0; i < atts.length; i++) ('attachment', i),
    for (final k in keys.where((k) => k.startsWith('old_') && isRgb(k))) ('sat', k),
    for (final k in keys.where((k) => k.startsWith('new_') && !isRgb(k))) ('sat', k),
  ];

  for (final (kind, ref) in queue) {
    if (_totalImageBytes(next) <= maxBytes) break;
    if (kind == 'sat') {
      final key = ref as String;
      final entry = sat[key];
      if (entry is Map && entry['map'] != null) {
        sat[key] = {...entry, 'map': null, 'unavailable': true};
        dropped.add('satellite:$key');
      }
    } else if (kind == 'device') {
      final i = ref as int;
      final d = dev[i];
      if (d is Map && d['image_base64'] != null) {
        dev[i] = {...d, 'image_base64': null, 'unavailable': true};
        dropped.add('device_imagery:$i');
      }
    } else {
      final i = ref as int;
      if (atts[i] != null) {
        atts[i] = null;
        dropped.add('advanced_ai.attachment:$i');
      }
    }
  }
  if (next['advanced_ai'] is Map && (next['advanced_ai'] as Map)['attachments'] is List) {
    (next['advanced_ai'] as Map)['attachments'] = atts.where((a) => a != null).toList();
  }
  return (payload: next, dropped: dropped);
}

/// Runs [capDataUrl] off the UI isolate where possible.
Future<String?> capDataUrlAsync(String dataUrl, {int maxEdge = maxImageEdgePx, int maxBytes = maxImageBytes}) =>
    compute(_capWorker, (dataUrl, maxEdge, maxBytes));

String? _capWorker((String, int, int) a) => capDataUrl(a.$1, maxEdge: a.$2, maxBytes: a.$3);

/// Runs [worker] over [items] with at most [limit] in flight.
Future<List<R>> runWithConcurrency<T, R>(List<T> items, int limit, Future<R> Function(T item) worker) async {
  final results = List<R?>.filled(items.length, null);
  var cursor = 0;
  final n = items.isEmpty ? 0 : (limit < items.length ? limit : items.length);
  await Future.wait([
    for (var r = 0; r < (n < 1 ? 1 : n); r++)
      () async {
        while (true) {
          final i = cursor++;
          if (i >= items.length) return;
          results[i] = await worker(items[i]);
        }
      }(),
  ]);
  return results.cast<R>();
}

/// Localised labels for the report language (`tRep` in the web).
class ReportLabels {
  ReportLabels(this.lang);
  final String lang;
  String get(String path) => WebT.get(path, lang: lang);
  Map<String, String> map(String path) => WebT.map(path, lang: lang);
}

/// Label localisation step of `generatePdfBlob` (IoT status, leaf diagnosis,
/// soil, crops and the crop/yield input tables).
Map<String, dynamic> localiseReportLabels(Map<String, dynamic> data, ReportLabels t) {
  var iotStatus = '${data['iot_ai_status'] ?? 'Unknown'}';
  if (iotStatus == 'Healthy' || iotStatus == 'صحة جيدة') {
    iotStatus = t.get('dashboard.healthy');
  } else if (iotStatus.contains('Stress') || iotStatus.contains('إجهاد')) {
    iotStatus = t.get('dashboard.stress');
  }

  final leaf = data['leaf_diagnosis'] is Map ? data['leaf_diagnosis'] as Map : const {};
  var leafDiag = '${leaf['diagnosis'] ?? ''}';
  if (leafDiag.isNotEmpty) {
    final diseases = t.map('leaf.diseases');
    final snaked = leafDiag.replaceAll(' - ', '___').replaceAll(' ', '_');
    leafDiag = diseases[leafDiag] ?? diseases[snaked] ?? leafDiag;
  }

  final soilCls = data['soil_classification'] is Map ? data['soil_classification'] as Map : const {};
  var soil = '${soilCls['soil_type'] ?? ''}';
  soil = t.map('crops.soil_types')[soil] ?? soil;

  final cropNames = t.map('crops.crop_names');
  final crops = [
    for (final c in (data['crop_recommendations'] is List ? data['crop_recommendations'] as List : const []).take(5))
      if (c is Map) {...c, 'crop': cropNames['${c['crop']}'] ?? c['crop']} else c,
  ];

  final cropInputs = <String, dynamic>{};
  final ci = data['crop_inputs'];
  if (ci is Map && ci.isNotEmpty) {
    cropInputs[t.get('crops.inputs.n')] = ci['N'];
    cropInputs[t.get('crops.inputs.p')] = ci['P'];
    cropInputs[t.get('crops.inputs.k')] = ci['K'];
    cropInputs[t.get('crops.inputs.temp')] = ci['temperature'];
    cropInputs[t.get('crops.inputs.hum')] = ci['humidity'];
    cropInputs[t.get('crops.inputs.ph')] = ci['ph'];
    cropInputs[t.get('crops.waterLabel')] = ci['rainfall'];
  }

  final yieldInputs = <String, dynamic>{};
  final yi = data['yield_inputs'];
  if (yi is Map && yi.isNotEmpty) {
    yieldInputs[t.get('yield.inputs.crop')] = t.map('yield.crops')['${yi['Crop']}'] ?? yi['Crop'];
    yieldInputs[t.get('yield.inputs.water')] = yi['Rainfall'];
    yieldInputs[t.get('yield.inputs.n')] = yi['N'];
    yieldInputs[t.get('yield.inputs.p')] = yi['P'];
    yieldInputs[t.get('yield.inputs.k')] = yi['K'];
    yieldInputs[t.get('yield.inputs.temp')] = yi['Temperature'];
    yieldInputs[t.get('yield.inputs.hum')] = yi['Humidity'];
    yieldInputs[t.get('yield.inputs.ph')] = yi['pH'];
  }

  return {
    'iot_ai_status': iotStatus,
    'leaf_diagnosis': leafDiag,
    'soil_type': soil,
    'crop_recommendations': crops,
    'crop_inputs': cropInputs,
    'yield_inputs': yieldInputs,
  };
}
