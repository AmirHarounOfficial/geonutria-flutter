import '../../core/network/sse.dart' show stripThink;

/// Port of the web `utils/aiParsers.js`: best-effort structure recovered from
/// the models' markdown answers. An empty list / null is a normal outcome.

class CropRecommendation {
  const CropRecommendation(this.crop, this.confidence);
  final String crop;
  final double confidence;

  Map<String, dynamic> toJson() => {'crop': crop, 'confidence': confidence};
}

/// Strip markdown emphasis, list markers and stray pipes from a candidate name.
String _cleanName(String raw) {
  var s = raw.replaceAll(RegExp(r'\*\*|__|[*_`|]'), '');
  s = s.replaceFirst(RegExp(r'^\s*\d+[.)]\s*'), '');
  s = s.replaceFirst(RegExp(r'^\s*[-+•]\s*'), '');
  s = s.replaceFirst(RegExp(r'[:：].*$'), '');
  s = s.replaceFirst(RegExp(r'\s*\([^)]*\d[^)]*\)\s*$'), '');
  s = s.replaceFirst(
    RegExp(
      r'[\s\-–—,]*(?:with|at|around|approximately)?\s*\d{1,3}(?:\.\d+)?\s*(?:%|\/\s*100)\s*(?:confidence|suitability|match|ثقة)?\s*$',
      caseSensitive: false,
    ),
    '',
  );
  return s.trim();
}

/// Pull a confidence percentage out of a line, if one is present.
double _extractConfidence(String line) {
  final patterns = [
    RegExp(r'\((\d{1,3}(?:\.\d+)?)\s*%\)'),
    RegExp(r'(\d{1,3}(?:\.\d+)?)\s*%'),
    RegExp(r'(\d{1,3}(?:\.\d+)?)\s*\/\s*100'),
  ];
  for (final re in patterns) {
    final m = re.firstMatch(line);
    if (m != null) {
      final n = double.tryParse(m.group(1)!);
      if (n != null && n >= 0 && n <= 100) return (n * 100).round() / 100;
    }
  }
  return 0;
}

/// `parseCropRecommendations`: at most 5 `{crop, confidence}` items from
/// numbered/bulleted lists and table rows.
List<CropRecommendation> parseCropRecommendations(String markdown) {
  final text = stripThink(markdown);
  if (text.isEmpty) return const [];
  final out = <CropRecommendation>[];
  final seen = <String>{};
  void push(String name, double confidence) {
    final crop = _cleanName(name);
    if (crop.isEmpty || crop.length > 40 || crop.split(RegExp(r'\s+')).length > 4) return;
    if (RegExp(r'^(crop|recommendation|name|confidence|rank|suitability)$', caseSensitive: false)
        .hasMatch(crop)) {
      return;
    }
    final key = crop.toLowerCase();
    if (!seen.add(key)) return;
    out.add(CropRecommendation(crop, confidence));
  }

  for (final line in text.split('\n')) {
    if (out.length >= 5) break;
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed.startsWith('|') && trimmed.endsWith('|') && trimmed.length >= 2) {
      final cells = trimmed.substring(1, trimmed.length - 1).split('|').map((c) => c.trim()).toList();
      if (cells.isNotEmpty && !RegExp(r'^[-: ]+$').hasMatch(cells[0])) {
        push(cells[0], _extractConfidence(trimmed));
      }
      continue;
    }
    if (RegExp(r'^\s*(\d+[.)]|[-+•])\s+').hasMatch(trimmed)) {
      push(trimmed, _extractConfidence(trimmed));
    }
  }
  return out.take(5).toList();
}

class YieldRange {
  const YieldRange(this.low, this.high, this.unit);
  final double low;
  final double high;

  /// `kg/acre`, `kg/ha` or `kg` (no area unit stated).
  final String unit;
}

/// `parseYieldRange`: a yield figure or range with its unit, or null.
YieldRange? parseYieldRange(String markdown) {
  final text = stripThink(markdown);
  if (text.isEmpty) return null;
  const num = r'(?:\d{1,3}(?:[,\s]\d{3})+|\d+)(?:\.\d+)?';
  const unitWords = r'(kg\s*\/?\s*acre|kg\s*\/?\s*hectare|kg\s*\/?\s*ha|kg|كجم|كيلو)';
  double? toNum(String s) => double.tryParse(s.replaceAll(RegExp(r'[,\s]'), ''));
  String normUnit(String raw) {
    final u = raw.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    if (u.contains('acre')) return 'kg/acre';
    if (u.contains('hectare') || u.contains('ha')) return 'kg/ha';
    return 'kg';
  }

  final range = RegExp('($num)\\s*(?:-|–|—|to|إلى)\\s*($num)\\s*$unitWords', caseSensitive: false)
      .firstMatch(text);
  if (range != null) {
    final low = toNum(range.group(1)!);
    final high = toNum(range.group(2)!);
    if (low != null && high != null) {
      return YieldRange(low < high ? low : high, low < high ? high : low, normUnit(range.group(3)!));
    }
  }
  final scalar = RegExp('($num)\\s*$unitWords', caseSensitive: false).firstMatch(text);
  if (scalar != null) {
    final v = toNum(scalar.group(1)!);
    if (v != null) return YieldRange(v, v, normUnit(scalar.group(2)!));
  }
  return null;
}
