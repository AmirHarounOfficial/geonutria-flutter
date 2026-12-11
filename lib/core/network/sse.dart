import 'dart:convert';

/// One event decoded from a server-sent-events AI stream.
///
/// Mirrors the web `utils/sseStream.js` `readSSE`: content and reasoning are
/// split (including text inside `<think>…</think>`), `geonutria` objects are
/// surfaced as [meta], `error` objects as [error], `[DONE]` as [done].
class SseEvent {
  const SseEvent._({this.content, this.reasoning, this.meta, this.error, this.done = false});

  const SseEvent.content(String text) : this._(content: text);
  const SseEvent.reasoning(String text) : this._(reasoning: text);
  const SseEvent.meta(Map<String, dynamic> m) : this._(meta: m);
  const SseEvent.error(String message) : this._(error: message);
  const SseEvent.done() : this._(done: true);

  final String? content;
  final String? reasoning;
  final Map<String, dynamic>? meta;
  final String? error;
  final bool done;
}

/// Stateful decoder. Feed raw text chunks with [add]; call [close] at the end.
class SseDecoder {
  String _buffer = '';
  bool _inThink = false;

  List<SseEvent> add(String chunk) {
    _buffer += chunk.replaceAll('\r\n', '\n');
    final out = <SseEvent>[];
    var idx = _buffer.indexOf('\n\n');
    while (idx >= 0) {
      final block = _buffer.substring(0, idx);
      _buffer = _buffer.substring(idx + 2);
      out.addAll(_parseBlock(block));
      idx = _buffer.indexOf('\n\n');
    }
    return out;
  }

  List<SseEvent> close() {
    final rest = _buffer;
    _buffer = '';
    return rest.trim().isEmpty ? const [] : _parseBlock(rest);
  }

  List<SseEvent> _parseBlock(String block) {
    final out = <SseEvent>[];
    for (final raw in block.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith(':') || !line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty) continue;
      if (payload == '[DONE]') {
        out.add(const SseEvent.done());
        continue;
      }
      dynamic obj;
      try {
        obj = jsonDecode(payload);
      } catch (_) {
        continue;
      }
      if (obj is! Map) continue;
      final err = obj['error'];
      if (err != null) {
        out.add(SseEvent.error(err is Map ? '${err['message'] ?? err}' : '$err'));
        continue;
      }
      final meta = obj['geonutria'];
      if (meta is Map) {
        out.add(SseEvent.meta(Map<String, dynamic>.from(meta)));
        continue;
      }
      final choices = obj['choices'];
      if (choices is List && choices.isNotEmpty && choices.first is Map) {
        final first = choices.first as Map;
        final delta = first['delta'];
        if (delta is Map) {
          var reasoning = delta['reasoning']?.toString();
          if (reasoning == null || reasoning.isEmpty) {
            final details = delta['reasoning_details'];
            if (details is List && details.isNotEmpty) {
              reasoning = details.whereType<Map>().map((d) => d['text'] ?? '').join();
            }
          }
          if (reasoning != null && reasoning.isNotEmpty) out.add(SseEvent.reasoning(reasoning));
          final c = delta['content'];
          if (c is String && c.isNotEmpty) out.addAll(_splitThink(c));
          continue;
        }
        final msg = first['message'];
        if (msg is Map && msg['content'] is String) {
          out.addAll(_splitThink(msg['content'] as String));
          continue;
        }
      }
      final content = obj['content'];
      if (content is String && content.isNotEmpty) out.addAll(_splitThink(content));
    }
    return out;
  }

  /// Routes text inside `<think>…</think>` to reasoning; state survives across tokens.
  List<SseEvent> _splitThink(String text) {
    final out = <SseEvent>[];
    var rest = text;
    while (rest.isNotEmpty) {
      if (_inThink) {
        final end = rest.indexOf('</think>');
        if (end < 0) {
          out.add(SseEvent.reasoning(rest));
          rest = '';
        } else {
          if (end > 0) out.add(SseEvent.reasoning(rest.substring(0, end)));
          rest = rest.substring(end + 8);
          _inThink = false;
        }
      } else {
        final start = rest.indexOf('<think>');
        if (start < 0) {
          out.add(SseEvent.content(rest));
          rest = '';
        } else {
          if (start > 0) out.add(SseEvent.content(rest.substring(0, start)));
          rest = rest.substring(start + 7);
          _inThink = true;
        }
      }
    }
    return out;
  }
}

/// `stripThink` from web `utils/aiParsers.js`: removes think blocks (also an
/// unterminated one) and fenced code blocks, then trims.
String stripThink(String text) {
  var t = text.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '');
  t = t.replaceAll(RegExp(r'<think>[\s\S]*$'), '');
  t = t.replaceAll(RegExp(r'```[\s\S]*?```'), '');
  return t.trim();
}
