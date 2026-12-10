import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../error/app_exception.dart';
import '../localization/app_lang.dart';
import '../logging/in_app_log_service.dart';
import '../storage/secure_session.dart';
import 'app_events.dart';
import 'paywall_notifier.dart';
import 'sse.dart';
import '../../features/report/report_store.dart';

/// A single streamed token, tagged with which channel it belongs to.
class ChatToken {
  const ChatToken._(this.text, this.isReasoning);
  const ChatToken.content(String text) : this._(text, false);
  const ChatToken.reasoning(String text) : this._(text, true);

  final String text;

  /// True when this is part of the model's chain of thought rather than the
  /// answer the user asked for.
  final bool isReasoning;
}

/// Thin wrapper over Dio that mirrors the web `apiService.js`:
/// - `Authorization: Bearer <token>` and `Accept-Language` on every call;
/// - `X-Credits-Remaining` / `X-Team-Credits` -> [CreditsUpdated];
/// - 401 while signed in -> [SessionExpired]; 402 -> paywall +
///   [InsufficientCreditsException];
/// - FastAPI `detail` (string or validation array) -> [AppException].
class ApiClient {
  ApiClient(this._session, {PaywallNotifier? paywall, Dio? dio})
    : _paywall = paywall,
      _dio = dio ?? Dio(_options) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _session.tokenSync;
          final auth = options.headers['Authorization'];
          final external = options.uri.host.isNotEmpty &&
              !options.uri.toString().startsWith(Env.apiBaseUrl);
          if (!external && token != null && token.isNotEmpty && (auth == null || auth == 'Bearer')) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          if (!external) {
            options.headers.putIfAbsent('Accept-Language', () => AppLang.isAr ? 'ar' : 'en');
          }
          reports.useUser(userId);
          options.extra['session_user_id'] = userId;
          final queryStr = options.queryParameters.isNotEmpty
              ? '\nQuery Parameters:\n${_formatJson(options.queryParameters)}'
              : '';
          final bodyStr = options.data != null && options.data is! FormData
              ? '\nRequest Body:\n${_formatJson(options.data)}'
              : '';
          InAppLogService.instance.network(
            method: options.method,
            url: options.uri.toString(),
            statusCode: null,
            message: 'Request ->',
            details: kDebugMode && !_sensitivePath(options.path)
                ? 'Headers: ${_redact(options.headers)}$queryStr$bodyStr'
                : null,
          );
          handler.next(options);
        },
        onResponse: (response, handler) {
          _publishMeta(response);
          if (response.requestOptions.extra['session_user_id'] == userId &&
              response.requestOptions.responseType != ResponseType.stream) {
            reports.capture(
              response.requestOptions.path,
              response.data,
              body: response.requestOptions.data,
              query: response.requestOptions.queryParameters,
            );
          }
          InAppLogService.instance.network(
            method: response.requestOptions.method,
            url: response.requestOptions.uri.toString(),
            statusCode: response.statusCode,
            message: 'Response <- OK',
            details: kDebugMode &&
                    !_sensitivePath(response.requestOptions.path) &&
                    response.requestOptions.responseType == ResponseType.json
                ? 'Incoming Response Body:\n${_formatJson(response.data)}'
                : null,
          );
          handler.next(response);
        },
        onError: (e, handler) {
          final respData = e.response?.data;
          final respStr = respData != null && respData is! ResponseBody
              ? '\nIncoming Response Body:\n${_formatJson(respData)}'
              : '';
          InAppLogService.instance.network(
            method: e.requestOptions.method,
            url: e.requestOptions.uri.toString(),
            statusCode: e.response?.statusCode,
            message: 'Response Error: ${e.message ?? e.error}',
            details:
                'Type: ${e.type}\nStatus Code: ${e.response?.statusCode}\nError: ${e.error}$respStr',
            isError: true,
          );
          final resp = e.response;
          if (resp != null) _publishMeta(resp);
          if (resp?.statusCode == 401 &&
              _session.tokenSync != null &&
              !_publicPath(e.requestOptions.path)) {
            AppEvents.emit(const SessionExpired());
          }
          if (resp?.statusCode == 402) {
            _paywall?.trigger();
            handler.reject(
              DioException(
                requestOptions: e.requestOptions,
                error: const InsufficientCreditsException(),
                response: e.response,
                type: e.type,
              ),
            );
            return;
          }
          handler.next(e);
        },
      ),
    );
  }

  final SecureSession _session;
  final PaywallNotifier? _paywall;
  final Dio _dio;
  final ReportStore reports = ReportStore();

  /// The underlying Dio, for features that need raw byte downloads.
  Dio get dio => _dio;

  Future<String?> reportImage(String? path) async {
    if (path == null || path.isEmpty) return null;
    try {
      final response = await _dio.get<List<int>>(
        Env.resolveMedia(path),
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty || bytes.length > 10000000) return null;
      final codec = await ui.instantiateImageCodec(
        Uint8List.fromList(bytes),
        targetWidth: 800,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
          if (data == null || data.lengthInBytes > 500000) return null;
          return 'data:image/png;base64,${base64Encode(data.buffer.asUint8List())}';
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  static final BaseOptions _options = BaseOptions(
    baseUrl: Env.apiBaseUrl,
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 180),
    headers: {'Accept': 'application/json'},
  );

  int? get userId => _session.userId;

  /// Current bearer token (for WebSocket `?token=` and raw downloads).
  String? get token => _session.tokenSync;

  /// `wsUrl(path)` from apiService.js: ws(s) URL with `?token=`.
  String wsUrl(String path) {
    final base = Env.wsBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    final p = path.startsWith('/') ? path : '/$path';
    final t = Uri.encodeQueryComponent(token ?? '');
    return '$base$p${p.contains('?') ? '&' : '?'}token=$t';
  }

  /// Headers for requests made outside Dio (e.g. authenticated images).
  Map<String, String> get authHeaders => {
    if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
    'Accept-Language': AppLang.isAr ? 'ar' : 'en',
  };

  /// Merge the current `user_id` into a query map. The server checks it
  /// against the bearer token (a mismatch is a 403).
  Map<String, dynamic> authQuery([Map<String, dynamic>? extra]) {
    final uid = _session.userId;
    return {'user_id': ?uid, ...?extra};
  }

  void _publishMeta(Response<dynamic> response) {
    try {
      final remaining = response.headers.value('x-credits-remaining');
      if (remaining != null && remaining.isNotEmpty) {
        final ai = int.tryParse(remaining) ?? double.tryParse(remaining)?.toInt();
        if (ai != null) {
          final team = response.headers.value('x-team-credits');
          final charged = response.headers.value('x-credits-charged');
          AppEvents.emit(CreditsUpdated(
            aiCredits: ai,
            teamCredits: team == null || team.isEmpty ? null : int.tryParse(team),
            charged: int.tryParse(charged ?? '') ?? 0,
          ));
        }
      }
    } catch (_) {
      // Bookkeeping must never break a request.
    }
  }

  static const _publicPaths = {
    '/login', '/register', '/verify-otp', '/resend-otp', '/google-login',
    '/google-register', '/forgot-password', '/reset-password', '/app-config',
  };

  bool _publicPath(String path) => _publicPaths.contains(path.split('?').first);

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    return _wrap(() async {
      final res = await _dio.get(path, queryParameters: query);
      return res.data;
    });
  }

  Future<dynamic> post(String path, {Object? body, Map<String, dynamic>? query}) async {
    return _wrap(() async {
      final res = await _dio.post(path, data: body, queryParameters: query);
      return res.data;
    });
  }

  Future<dynamic> put(String path, {Object? body, Map<String, dynamic>? query}) async {
    return _wrap(() async {
      final res = await _dio.put(path, data: body, queryParameters: query);
      return res.data;
    });
  }

  Future<dynamic> patch(String path, {Object? body, Map<String, dynamic>? query}) async {
    return _wrap(() async {
      final res = await _dio.patch(path, data: body, queryParameters: query);
      return res.data;
    });
  }

  Future<dynamic> delete(String path, {Object? body, Map<String, dynamic>? query}) async {
    return _wrap(() async {
      final res = await _dio.delete(path, data: body, queryParameters: query);
      return res.data;
    });
  }

  /// Multipart upload. [files] maps a form field name to a [MultipartFile].
  Future<dynamic> upload(
    String path, {
    required Map<String, MultipartFile> files,
    Map<String, dynamic>? fields,
    Map<String, dynamic>? query,
    String method = 'POST',
  }) async {
    return uploadMany(
      path,
      files: [for (final e in files.entries) MapEntry(e.key, e.value)],
      fields: fields,
      query: query,
      method: method,
    );
  }

  /// Multipart upload allowing repeated field names (e.g. several `files`).
  Future<dynamic> uploadMany(
    String path, {
    required List<MapEntry<String, MultipartFile>> files,
    Map<String, dynamic>? fields,
    Map<String, dynamic>? query,
    String method = 'POST',
  }) async {
    return _wrap(() async {
      final form = FormData();
      fields?.forEach((k, v) {
        if (v != null) form.fields.add(MapEntry(k, '$v'));
      });
      form.files.addAll(files);
      final res = await _dio.request(
        path,
        data: form,
        queryParameters: query,
        options: Options(method: method),
      );
      return res.data;
    });
  }

  /// GET raw bytes (receipts, images behind auth).
  Future<Response<List<int>>> getBytes(String path, {Map<String, dynamic>? query}) {
    return _wrap(() => _dio.get<List<int>>(
          path,
          queryParameters: query,
          options: Options(responseType: ResponseType.bytes),
        ));
  }

  /// POST that streams an SSE AI response and yields decoded events
  /// (web `readSSE`). Credits are re-read once the stream ends, because the
  /// server charges when a stream starts and refunds if the AI fails.
  Stream<SseEvent> streamSse(String path, {Object? body, Map<String, dynamic>? query}) async* {
    final streamUser = userId;
    final answer = StringBuffer();
    Response<dynamic> resp;
    try {
      resp = await _dio.post(
        path,
        data: body,
        queryParameters: query,
        options: Options(
          responseType: ResponseType.stream,
          headers: {'Accept': 'text/event-stream'},
        ),
      );
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is ResponseBody && e.error is! AppException) {
        String text = '';
        try {
          text = await utf8.decoder.bind(data.stream.cast<List<int>>()).join();
        } catch (_) {}
        dynamic parsed = text;
        try {
          parsed = jsonDecode(text);
        } catch (_) {}
        final msg = _extractMessage(parsed);
        throw AppException(
          msg ?? 'API Error (${e.response?.statusCode})',
          statusCode: e.response?.statusCode,
        );
      }
      throw _mapDio(e);
    }

    final decoder = SseDecoder();
    final data = resp.data;
    Stream<String> chunks;
    if (data is ResponseBody) {
      chunks = utf8.decoder.bind(data.stream.cast<List<int>>());
    } else if (data is String) {
      chunks = Stream.value(data);
    } else if (data is List<int>) {
      chunks = Stream.value(utf8.decode(data, allowMalformed: true));
    } else if (data is Map || data is List) {
      // A server that answered with plain JSON instead of a stream.
      chunks = Stream.value('data: ${jsonEncode(data)}\n\n');
    } else {
      chunks = const Stream.empty();
    }
    var finished = false;
    try {
      await for (final chunk in chunks) {
        for (final ev in decoder.add(chunk)) {
          if (ev.done) {
            finished = true;
            break;
          }
          if (ev.content != null) answer.write(ev.content);
          yield ev;
        }
        if (finished) break;
      }
      if (!finished) {
        for (final ev in decoder.close()) {
          if (ev.done) break;
          if (ev.content != null) answer.write(ev.content);
          yield ev;
        }
      }
    } finally {
      Timer(const Duration(milliseconds: 300), () => AppEvents.emit(const RefreshCredits()));
      if (streamUser == userId && body is Map) {
        reports.captureStream(path, body, answer.toString());
      }
    }
  }

  /// Adapter over [streamSse] for call sites that want plain tokens; throws
  /// on a stream `error` event.
  Stream<ChatToken> streamChatTokens(String path, {Object? body}) async* {
    await for (final ev in streamSse(path, body: body)) {
      if (ev.error != null) throw AppException(ev.error!);
      if (ev.reasoning != null && ev.reasoning!.isNotEmpty) yield ChatToken.reasoning(ev.reasoning!);
      if (ev.content != null && ev.content!.isNotEmpty) yield ChatToken.content(ev.content!);
    }
  }

  /// Uploads an attachment for the AI chat and returns the multimodal content
  /// block to embed in the message.
  Future<Map<String, dynamic>?> uploadChatMedia({
    required List<int> bytes,
    required String fileName,
    String prompt = '',
  }) async {
    final data = await upload(
      '/v1/upload-media',
      files: {'file': MultipartFile.fromBytes(bytes, filename: fileName)},
      fields: {'prompt': prompt},
    );
    final block = (data is Map) ? data['content_block'] : null;
    if (block is Map) return block.cast<String, dynamic>();
    return null;
  }

  /// POST that expects a binary PDF response (`postPdf` + `describePdfFailure`).
  Future<Uint8List> postPdf(String path, {Object? body}) async {
    Response<List<int>> res;
    try {
      res = await _dio.post<List<int>>(
        path,
        data: body,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': 'application/pdf'},
        ),
      );
    } on DioException catch (e) {
      final err = e.error;
      if (err is AppException) throw err;
      final status = e.response?.statusCode;
      final raw = e.response?.data;
      if (raw is List<int>) {
        throw AppException(_describePdfFailure(status, raw), statusCode: status);
      }
      throw _mapDio(e);
    }
    final bytes = Uint8List.fromList(res.data ?? const []);
    final type = (res.headers.value('content-type') ?? '').toLowerCase();
    if (!type.contains('application/pdf')) {
      throw AppException(_describePdfFailure(res.statusCode, bytes));
    }
    if (bytes.isEmpty) {
      throw AppException(AppLang.isAr
          ? 'أعاد الخادم ملف PDF فارغاً. حاول مرة أخرى.'
          : 'The server returned an empty PDF file. Please try again.');
    }
    // Content-Type alone is not proof: a real PDF starts with "%PDF".
    final head = utf8.decode(bytes.take(1024).toList(), allowMalformed: true);
    if (!head.contains('%PDF')) {
      throw AppException(_describePdfFailure(res.statusCode, bytes));
    }
    return bytes;
  }

  String _describePdfFailure(int? status, List<int> raw) {
    final text = utf8.decode(raw, allowMalformed: true).trim();
    final ok = status != null && status >= 200 && status < 300;
    try {
      final json = jsonDecode(text);
      if (json is Map) {
        final d = json['detail'];
        if (d is String) return 'The server could not build the PDF (HTTP $status): $d';
        if (d is List) {
          final parts = d.take(5).map((x) {
            if (x is Map) {
              final loc = x['loc'] is List ? (x['loc'] as List).join('.') : '${x['loc'] ?? ''}';
              return '$loc: ${x['msg'] ?? ''}';
            }
            return '$x';
          }).join('; ');
          return 'The server rejected the report data (HTTP $status): $parts';
        }
        if (ok) {
          return 'The server returned report data instead of a PDF. Please try again.';
        }
      }
    } catch (_) {}
    if (text.startsWith('<')) {
      return ok
          ? 'The server returned an HTML page instead of a PDF. Please try again.'
          : 'The server returned an error page (HTTP $status). Please try again.';
    }
    return 'The server did not return a valid PDF (HTTP $status). Please try again.';
  }

  Future<T> _wrap<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw _mapDio(e);
    }
  }

  /// `errorFromResponse` from apiService.js plus network handling.
  AppException _mapDio(DioException e) {
    final err = e.error;
    if (err is AppException) return err;
    final code = e.response?.statusCode;
    final serverMsg = _extractMessage(e.response?.data);
    if (serverMsg != null && serverMsg.isNotEmpty) {
      if (serverMsg.trim() == 'Internal Server Error') {
        return AppException(
          AppLang.isAr
              ? 'الخادم غير متاح مؤقتاً. حاول مرة أخرى بعد قليل.'
              : 'Server temporarily unavailable. Please try again shortly.',
          statusCode: code ?? 500,
        );
      }
      return AppException(serverMsg, statusCode: code);
    }
    if (e.response == null) {
      return NetworkException(
        AppLang.isAr
            ? 'تعذر الاتصال بالخادم. تأكد من الإنترنت وحاول مرة أخرى.'
            : 'Could not reach the server. Check your connection and try again.',
      );
    }
    return AppException('Request failed${code != null ? ' (HTTP $code)' : ''}', statusCode: code);
  }

  String? _extractMessage(dynamic data) {
    if (data is List<int>) {
      try {
        data = jsonDecode(utf8.decode(data, allowMalformed: true));
      } catch (_) {
        return null;
      }
    }
    if (data is Map) {
      final detail = data['detail'];
      if (detail is String && detail.isNotEmpty) return detail;
      if (detail is List && detail.isNotEmpty) {
        return detail.map((d) => d is Map ? '${d['msg'] ?? d}' : '$d').join('; ');
      }
      if (detail != null) return '$detail';
      if (data['message'] != null) return '${data['message']}';
      return null;
    }
    if (data is String && data.trim().isNotEmpty) {
      final t = data.trim();
      if (t.startsWith('<')) return null; // HTML error page
      return t.length > 300 ? t.substring(0, 300) : t;
    }
    return null;
  }
}

String _formatJson(dynamic data) {
  data = _redact(data);
  if (data == null) return 'null';
  try {
    if (data is Map || data is List) {
      const encoder = JsonEncoder.withIndent('  ');
      final out = encoder.convert(data);
      return out.length > 4000 ? '${out.substring(0, 4000)}…' : out;
    }
    if (data is String && (data.startsWith('{') || data.startsWith('['))) {
      final decoded = jsonDecode(data);
      const encoder = JsonEncoder.withIndent('  ');
      return encoder.convert(decoded);
    }
  } catch (_) {}
  final s = '$data';
  return s.length > 4000 ? '${s.substring(0, 4000)}…' : s;
}

bool _sensitivePath(String path) =>
    path.contains('login') ||
    path.contains('register') ||
    path.contains('password') ||
    path.contains('otp');

dynamic _redact(dynamic data) {
  if (data is Map) {
    return {
      for (final entry in data.entries)
        entry.key: RegExp('password|token|authorization|cookie|otp', caseSensitive: false)
                .hasMatch('${entry.key}')
            ? '[REDACTED]'
            : _redact(entry.value),
    };
  }
  if (data is List) return data.map(_redact).toList();
  return data;
}
