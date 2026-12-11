import '../../../core/config/env.dart';

/// One index package from `/satellite-analysis`.
class IndexResult {
  const IndexResult({
    required this.key,
    this.currentUrl,
    this.pastUrl,
    this.currentVal,
    this.pastVal,
    this.currentInsight = '',
    this.pastInsight = '',
  });

  final String key; // ndvi, ndmi, ndwi, ndre, gndvi, savi
  final String? currentUrl;
  final String? pastUrl;
  final double? currentVal;
  final double? pastVal;
  final String currentInsight;
  final String pastInsight;

  static double? _num(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
  static String? _str(dynamic v) => v == null || '$v'.isEmpty ? null : '$v';

  factory IndexResult.fromJson(String key, Map<String, dynamic> j) => IndexResult(
    key: key,
    currentUrl: _str(j['current_url']),
    pastUrl: _str(j['past_url']),
    currentVal: _num(j['current_val']),
    pastVal: _num(j['past_val']),
    currentInsight: '${j['current_insight'] ?? ''}',
    pastInsight: '${j['past_insight'] ?? ''}',
  );
}

/// A successful `/satellite-analysis` response. [raw] is kept whole because
/// the AI insight and the report need `meta`, `indices` and `rgb` verbatim.
class SatelliteResult {
  const SatelliteResult({
    required this.raw,
    required this.indices,
    this.dateCurrent,
    this.datePast,
    this.areaKm2,
    this.rgbCurrentUrl,
    this.rgbPastUrl,
  });

  final Map<String, dynamic> raw;
  final List<IndexResult> indices;
  final String? dateCurrent;
  final String? datePast;
  final double? areaKm2;
  final String? rgbCurrentUrl;
  final String? rgbPastUrl;

  bool get hasRgb => raw['rgb'] is Map;
  Map<String, dynamic> get meta => raw['meta'] is Map ? Map<String, dynamic>.from(raw['meta']) : {};
  Map<String, dynamic> get indicesRaw => raw['indices'] is Map ? Map<String, dynamic>.from(raw['indices']) : {};

  /// Web `INDEX_ORDER`.
  static const order = ['ndvi', 'ndmi', 'ndwi', 'ndre', 'gndvi', 'savi'];

  static String media(String? path) => Env.resolveMedia(path);

  factory SatelliteResult.fromJson(Map<String, dynamic> j) {
    final meta = j['meta'] is Map ? Map<String, dynamic>.from(j['meta']) : <String, dynamic>{};
    final idx = j['indices'] is Map ? Map<String, dynamic>.from(j['indices']) : <String, dynamic>{};
    final rgb = j['rgb'] is Map ? Map<String, dynamic>.from(j['rgb']) : <String, dynamic>{};
    return SatelliteResult(
      raw: j,
      dateCurrent: IndexResult._str(meta['date_current']),
      datePast: IndexResult._str(meta['date_past']),
      areaKm2: IndexResult._num(meta['area_km2']),
      indices: [
        for (final key in order)
          if (idx[key] is Map) IndexResult.fromJson(key, Map<String, dynamic>.from(idx[key])),
      ],
      rgbCurrentUrl: IndexResult._str(rgb['current_url']),
      rgbPastUrl: IndexResult._str(rgb['past_url']),
    );
  }
}

/// One queued aerial photo for palm counting.
class AerialItem {
  const AerialItem({required this.bytes, required this.name, this.status = 'pending', this.count = 0, this.annotatedImage});
  final List<int> bytes;
  final String name;

  /// pending | processing | success | error
  final String status;
  final int count;
  final String? annotatedImage;

  AerialItem copyWith({String? status, int? count, String? annotatedImage}) => AerialItem(
    bytes: bytes,
    name: name,
    status: status ?? this.status,
    count: count ?? this.count,
    annotatedImage: annotatedImage ?? this.annotatedImage,
  );
}
