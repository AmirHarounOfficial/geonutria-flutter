import 'package:flutter_test/flutter_test.dart';
import 'package:geonutria_mobile/core/error/app_exception.dart';
import 'package:geonutria_mobile/core/network/api_client.dart';
import 'package:geonutria_mobile/core/network/sse.dart';
import 'package:geonutria_mobile/core/storage/secure_session.dart';
import 'package:geonutria_mobile/features/advanced_ai/advanced_ai_cubit.dart';

class ChatApi extends ApiClient {
  ChatApi() : super(SecureSession());
  final requests = <Map>[];
  Object? fail;

  @override
  Stream<SseEvent> streamSse(String path, {Object? body, Map<String, dynamic>? query}) async* {
    expect(path, '/v1/openrouter-chat');
    requests.add(body as Map);
    if (fail != null) throw fail!;
    yield const SseEvent.reasoning('Thinking');
    yield const SseEvent.meta({'not_agri': true, 'premium_used': true});
    yield const SseEvent.content('Answer');
  }

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async => throw const AppException('offline');
}

void main() {
  for (final lang in ['ar', 'en']) {
    test('Attachment requests match the web contract in $lang', () async {
      final api = ChatApi();
      final cubit = AdvancedAiCubit(api, autoStart: false);
      const uri = 'data:image/png;base64,iVBORw0KGgo=';
      await cubit.send(
        'Describe this soil',
        lang: lang,
        attachment: const AiAttachment(name: 'photo.png', mime: 'image/png', dataUri: uri),
        farmId: 4,
        context: const {'location': 'Giza', 'season': '', 'cropType': 'mango'},
      );
      expect(api.requests.single, {
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': 'Describe this soil'},
              {
                'type': 'image_url',
                'image_url': {'url': uri},
              },
            ],
          },
        ],
        'stream': true,
        'lang': lang,
        'reasoning': {'effort': 'high'},
        'answer_now': false,
        'premium': false,
        'farm_id': 4,
        'context': {'location': 'Giza', 'season': '', 'cropType': 'mango'},
      });
      final answer = cubit.state.messages.last;
      expect(answer.content, 'Answer');
      expect(answer.thinking, 'Thinking');
      expect(answer.notAgri, isTrue);
      expect(answer.premiumUsed, isTrue);
      expect(cubit.state.isTyping, isFalse);
      await cubit.close();
    });
  }

  test('Suggestion prefix is sent to the API but not displayed', () async {
    final api = ChatApi();
    final cubit = AdvancedAiCubit(api, autoStart: false);
    await cubit.send('Deep dive', prefix: '[SYSTEM INSTRUCTION: Perform a deep-dive diagnosis]', lang: 'en');
    expect(api.requests.single['messages'], [
      {'role': 'user', 'content': '[SYSTEM INSTRUCTION: Perform a deep-dive diagnosis]\n\nDeep dive'},
    ]);
    expect(cubit.state.messages.first.content, 'Deep dive');
    await cubit.close();
  });

  test('A failed send appends an error message and later history keeps it, as on the web', () async {
    final api = ChatApi();
    final cubit = AdvancedAiCubit(api, autoStart: false);
    await cubit.send('First', lang: 'en');
    api.fail = const AppException('Temporary failure');
    await cubit.send('Failed', lang: 'en', errorLabel: 'Error occurred');
    expect(cubit.state.messages.last.content, '**Error occurred**: Temporary failure');
    api.fail = null;
    await cubit.send('Retry', lang: 'en');
    expect(api.requests.last['messages'], [
      {'role': 'user', 'content': 'First'},
      {'role': 'assistant', 'content': 'Answer'},
      {'role': 'user', 'content': 'Failed'},
      {'role': 'assistant', 'content': '**Error occurred**: Temporary failure'},
      {'role': 'user', 'content': 'Retry'},
    ]);
    await cubit.close();
  });

  for (final lang in ['ar', 'en']) {
    test('402 shows the web no-credits text in $lang', () async {
      final api = ChatApi()..fail = const InsufficientCreditsException();
      final cubit = AdvancedAiCubit(api, autoStart: false);
      await cubit.send('Hi', lang: lang, errorLabel: 'Error');
      expect(
        cubit.state.messages.last.content,
        lang == 'ar'
            ? '**Error**: رصيدك غير كافٍ. اشحن رصيدك ثم حاول مرة أخرى.'
            : '**Error**: Not enough credits. Top up and try again.',
      );
      await cubit.close();
    });
  }

  test('Sessions are kept across new chats with a 60-char preview', () async {
    final api = ChatApi();
    final cubit = AdvancedAiCubit(api, autoStart: false);
    await cubit.send('First question', lang: 'en');
    final firstId = cubit.state.sessionId;
    cubit.newChat();
    expect(cubit.state.messages, isEmpty);
    expect(cubit.state.sessions.single.id, firstId);
    expect(cubit.state.sessions.single.preview, 'First question');
    expect(cubit.state.sessions.single.messages.map((m) => m.role), ['user', 'assistant']);
    cubit.loadSession(cubit.state.sessions.single);
    expect(cubit.state.messages.last.content, 'Answer');
    await cubit.close();
  });
}
