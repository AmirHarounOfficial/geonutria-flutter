import 'package:equatable/equatable.dart';

/// Pesticide type ids are the Arabic strings the server expects
/// (web `PESTICIDE_TYPES`).
class PesticideType {
  const PesticideType({
    required this.id,
    required this.labelAr,
    required this.labelEn,
    required this.descAr,
    required this.descEn,
  });

  final String id;
  final String labelAr;
  final String labelEn;
  final String descAr;
  final String descEn;
}

const String insecticideId = 'حشرى';
const String fungicideId = 'فطرى';
const String herbicideId = 'حشائش';

const List<PesticideType> pesticideTypes = [
  PesticideType(id: insecticideId, labelAr: 'حشرى', labelEn: 'Insecticide', descAr: 'مكافحة الحشرات', descEn: 'Controls insects'),
  PesticideType(id: fungicideId, labelAr: 'فطرى', labelEn: 'Fungicide', descAr: 'مكافحة الفطريات', descEn: 'Controls fungi'),
  PesticideType(id: herbicideId, labelAr: 'مبيد حشائش', labelEn: 'Herbicide', descAr: 'مكافحة الأعشاب', descEn: 'Controls weeds'),
];

PesticideType? pesticideTypeById(String id) {
  for (final t in pesticideTypes) {
    if (t.id == id) return t;
  }
  return null;
}

/// Web `FORMULATION_GROUPS`: id -> formulation codes sent as `target_formulations`.
class FormulationGroup {
  const FormulationGroup({required this.id, required this.emoji, required this.labelAr, required this.labelEn, required this.values});

  final String id;
  final String emoji;
  final String labelAr;
  final String labelEn;
  final List<String> values;
}

const List<FormulationGroup> formulationGroups = [
  FormulationGroup(
    id: 'liquid',
    emoji: '💧',
    labelAr: 'سائل',
    labelEn: 'Liquid',
    values: ['EC', 'SC', 'SL', 'EW', 'OD', 'AS', 'SE', 'ME', 'DC', 'FL', 'FS', 'SS', 'WSC', 'سائل (L)'],
  ),
  FormulationGroup(
    id: 'powder',
    emoji: '🌫️',
    labelAr: 'بودرة / مسحوق',
    labelEn: 'Powder',
    values: ['SP', 'WP', 'DP', 'WS', 'مسحوق تعفير (D)', 'DF'],
  ),
  FormulationGroup(
    id: 'granules',
    emoji: '🔵',
    labelAr: 'محببات',
    labelEn: 'Granules',
    values: ['WG', 'SG', 'GR', 'MG', 'محبب (G)', 'DG', 'EG'],
  ),
  FormulationGroup(id: 'capsules', emoji: '💊', labelAr: 'كبسولات', labelEn: 'Capsules', values: ['CS', 'كبسولات (CAP)', 'ZC']),
  FormulationGroup(id: 'bait_gel', emoji: '🧪', labelAr: 'طعم / جل', labelEn: 'Bait/Gel', values: ['طعم (Bait)', 'جل (GEL)', 'CB']),
  FormulationGroup(id: 'tablets', emoji: '⬡', labelAr: 'أقراص', labelEn: 'Tablets', values: ['أقراص (TAB)']),
];

/// Spelling-insensitive key, same as the backend's `ingredient_key`:
/// 'Metalaxyl M' == 'metalaxyl-m'; [aliases] maps misspellings and synonyms.
String materialKey(String? s, [Map<String, String> aliases = const {}]) {
  final key = (s ?? '')
      .toLowerCase()
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r'[\s-]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return aliases[key] ?? key;
}

String typeKey(String? s) => (s ?? '').trim().replaceAll('ي', 'ى').replaceAll(RegExp(r'\s+'), ' ');

/// Items of the AI's "MATERIALS: [a, b, ...]" line. Some ingredient names
/// contain commas ("1,3-Dichloropropene"), so neighbouring pieces are
/// re-joined when that forms a known name; a written-out mixture adds its
/// single ingredients.
List<String> parseSuggestedMaterials(String listText, List<String> materials, Map<String, String> aliases) {
  final byKey = <String, String>{};
  for (final m in materials) {
    byKey.putIfAbsent(materialKey(m, aliases), () => m);
  }
  final pieces = listText.split(',').map((s) => s.trim().replaceAll(RegExp(r'''^['"]|['"]$'''), '')).toList();
  final found = <String>[];
  var i = 0;
  while (i < pieces.length) {
    var matched = false;
    final maxSpan = (pieces.length - i) < 4 ? pieces.length - i : 4;
    for (var span = maxSpan; span >= 1; span--) {
      final name = byKey[materialKey(pieces.sublist(i, i + span).join(','), aliases)];
      if (name != null) {
        if (!found.contains(name)) found.add(name);
        i += span;
        matched = true;
        break;
      }
    }
    if (!matched) {
      for (final part in pieces[i].split(RegExp(r'\s*[+&]\s*|\s+-\s*|\s*-\s+'))) {
        final name = byKey[materialKey(part, aliases)];
        if (name != null && !found.contains(name)) found.add(name);
      }
      i += 1;
    }
  }
  return found;
}

/// `GET /v1/pesticide-materials`.
class PesticideMaterials {
  const PesticideMaterials({required this.byType, required this.all, required this.aliases});

  factory PesticideMaterials.fromJson(dynamic d) {
    final byType = <String, List<String>>{};
    final m = d is Map ? d['materials'] : null;
    if (m is Map) {
      m.forEach((k, v) {
        if (v is List) byType['$k'] = v.map((e) => '$e').toList();
      });
    }
    final all = byType.values.expand((e) => e).toSet().toList()..sort(compareMaterials);
    final a = d is Map ? d['aliases'] : null;
    final aliases = a is Map ? a.map((k, v) => MapEntry('$k', '$v')) : const <String, String>{};
    return PesticideMaterials(byType: byType, all: all, aliases: aliases);
  }

  static const empty = PesticideMaterials(byType: {}, all: [], aliases: {});

  final Map<String, List<String>> byType;
  final List<String> all;
  final Map<String, String> aliases;
}

/// Stand-in for JS `localeCompare` (case-insensitive A–Z).
int compareMaterials(String a, String b) {
  final c = a.toLowerCase().compareTo(b.toLowerCase());
  return c != 0 ? c : a.compareTo(b);
}

class PesticideMessage extends Equatable {
  const PesticideMessage({required this.role, required this.content, this.thinking = '', this.suggestedActions});

  final String role;
  final String content;
  final String thinking;
  final List<String>? suggestedActions;

  bool get isAssistant => role == 'assistant';

  PesticideMessage copyWith({String? content, String? thinking}) => PesticideMessage(
        role: role,
        content: content ?? this.content,
        thinking: thinking ?? this.thinking,
        suggestedActions: suggestedActions,
      );

  Map<String, dynamic> toApi() => {'role': role, 'content': content};

  @override
  List<Object?> get props => [role, content, thinking, suggestedActions];
}
