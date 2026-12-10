import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

import 'app_lang.dart';

/// The web app's complete `TRANSLATIONS` table (`services/translationService.js`),
/// exported verbatim to `assets/data/web_translations.json`, so every screen
/// shows exactly the web wording in Arabic and English.
///
/// Usage: `context.wt('iot.title')`, `context.wtMap('globalContext.crops')`.
/// Strings the web keeps inline in components (`TXT = {ar, en}`) use
/// `context.l('English', 'عربي')`.
class WebT {
  WebT._();

  static Map<String, dynamic> _data = const {};

  static Future<void> load() async {
    try {
      final raw = await rootBundle.loadString('assets/data/web_translations.json');
      _data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      _data = const {};
    }
  }

  static dynamic _lookup(String lang, String path) {
    dynamic node = _data[lang];
    for (final part in path.split('.')) {
      if (node is Map && node.containsKey(part)) {
        node = node[part];
      } else {
        return null;
      }
    }
    return node;
  }

  /// String at a dotted [path] in [lang] (falls back to English, then to the
  /// last path segment).
  static String get(String path, {String? lang}) {
    final l = (lang ?? AppLang.current) == 'en' ? 'en' : 'ar';
    final v = _lookup(l, path) ?? _lookup('en', path);
    if (v is String) return v;
    if (v != null && v is! Map && v is! List) return '$v';
    return path.split('.').last;
  }

  /// Map at a dotted [path] (e.g. option tables), key → label.
  static Map<String, String> map(String path, {String? lang}) {
    final l = (lang ?? AppLang.current) == 'en' ? 'en' : 'ar';
    final v = _lookup(l, path) ?? _lookup('en', path);
    if (v is! Map) return const {};
    return {for (final e in v.entries) if (e.value is! Map) '${e.key}': '${e.value}'};
  }

  static bool has(String path) => _lookup('en', path) != null;
}

extension WebTX on BuildContext {
  bool get _ar => Localizations.maybeLocaleOf(this)?.languageCode != 'en';

  /// Web translation at [path] for the current locale.
  String wt(String path) => WebT.get(path, lang: _ar ? 'ar' : 'en');

  /// Web translation map at [path] for the current locale.
  Map<String, String> wtMap(String path) => WebT.map(path, lang: _ar ? 'ar' : 'en');

  /// Inline bilingual text (web `TXT = {ar, en}` dictionaries).
  String l(String en, String ar) => _ar ? ar : en;

  bool get isArabic => _ar;
}
