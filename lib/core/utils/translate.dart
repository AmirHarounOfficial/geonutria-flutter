import 'package:dio/dio.dart';

/// `TranslationService.translateText` from the web app: translates line by
/// line through the public Google endpoint; returns the original on error.
/// Used to re-translate an AI answer when the user switches language.
class TextTranslator {
  TextTranslator._();

  static final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
  ));

  static Future<String> translate(String text, String targetLang) async {
    if (text.isEmpty) return '';
    try {
      final lines = text.split('\n');
      final out = await Future.wait(lines.map((chunk) async {
        if (chunk.trim().isEmpty) return chunk;
        final res = await _dio.get<dynamic>(
          'https://translate.googleapis.com/translate_a/single',
          queryParameters: {'client': 'gtx', 'sl': 'auto', 'tl': targetLang, 'dt': 't', 'q': chunk},
        );
        final json = res.data;
        if (json is! List || json.isEmpty || json[0] is! List) return chunk;
        final joined = (json[0] as List).map((i) => i is List && i.isNotEmpty ? '${i[0] ?? ''}' : '').join();
        return joined.replaceAllMapped(RegExp(r'\*\*\s*(.*?)\s*\*\*'), (m) => '**${m[1]}**');
      }));
      return out.join('\n');
    } catch (_) {
      return text;
    }
  }
}
