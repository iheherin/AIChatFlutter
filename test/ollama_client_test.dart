import 'dart:convert';
import 'package:ai_chat_flutter/api/openrouter_client.dart';
import 'package:ai_chat_flutter/models/chat_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('Cloud models, balance and completions use HTTPS and the Ollama key',
      () async {
    final calls = <String>[];
    final api = OpenRouterClient(ChatService.ollamaCloud, 'fixture-key');
    await http.runWithClient(() async {
      final model = (await api.getModels()).single;
      expect(await api.getBalance(), '12.50 USD');
      final reply = await api.sendMessage('Привет', model['id']);
      expect(reply['choices'][0]['message']['content'], 'Привет!');
      expect(reply['usage']['total_tokens'], 7);
    },
        () => MockClient((request) async {
              expect(request.url.scheme, 'https');
              expect(request.url.host, 'ollama.com');
              expect(request.headers['Authorization'], 'Bearer fixture-key');
              calls.add(request.url.path);
              Object payload;
              switch (request.url.path) {
                case '/v1/models':
                  payload = {
                    'data': [
                      {'id': 'gpt-oss:20b'}
                    ]
                  };
                case '/api/balance':
                  payload = {
                    'included': {'balance_usd': 10},
                    'purchased': {'balance_usd': 2.5}
                  };
                case '/v1/chat/completions':
                  expect(request.method, 'POST');
                  final body = jsonDecode(utf8.decode(request.bodyBytes));
                  expect(body['model'], 'gpt-oss:20b');
                  expect(body['messages'][0]['content'], 'Привет');
                  payload = {
                    'choices': [
                      {
                        'message': {'content': 'Привет!'}
                      }
                    ],
                    'usage': {'total_tokens': 7}
                  };
                default:
                  throw StateError('Unexpected request');
              }
              return http.Response.bytes(utf8.encode(jsonEncode(payload)), 200);
            }));
    expect(calls, ['/v1/models', '/api/balance', '/v1/chat/completions']);
  });
  test('Rejected cloud keys surface an authentication error', () async {
    final api = OpenRouterClient(ChatService.ollamaCloud, 'invalid');
    await http.runWithClient(
        () =>
            expectLater(api.getBalance(), throwsA(isA<ProviderAccessDenied>())),
        () => MockClient((_) async => http.Response('{}', 401)));
  });

  test('VseGPT 400 preserves the provider explanation for a text request',
      () async {
    final api = OpenRouterClient(ChatService.vseGpt, 'fixture-key');
    const reason = 'Эта модель недоступна на текущем тарифе';
    await http.runWithClient(
      () => expectLater(
        api.sendMessage('Привет', 'openai/gpt-4o-mini'),
        throwsA(isA<ProviderRequestError>().having(
            (e) => e.toString(),
            'chat message',
            allOf(contains('VseGPT (HTTP 400)'), contains(reason)))),
      ),
      () => MockClient((request) async {
        expect(request.url.toString(),
            'https://api.vsegpt.ru/v1/chat/completions');
        expect(request.headers['Authorization'], 'Bearer fixture-key');
        final payload = jsonDecode(utf8.decode(request.bodyBytes));
        expect(payload['model'], 'openai/gpt-4o-mini');
        expect(payload['messages'], [
          {'role': 'user', 'content': 'Привет'}
        ]);
        return http.Response.bytes(
            utf8.encode(jsonEncode({
              'error': {'message': reason, 'code': 400}
            })),
            400);
      }),
    );
  });

  for (final (service, body, reason) in [
    (
      ChatService.openRouter,
      '{"error":{"message":"Key fixture-key reached its spending limit"}}',
      'Key [скрыто] reached its spending limit'
    ),
    (
      ChatService.ollamaCloud,
      '{"error":"Insufficient balance"}',
      'Insufficient balance'
    ),
    (ChatService.vseGpt, '<html>Payment required</html>', null),
  ]) {
    test('HTTP 402 from ${service.label} gives account guidance', () async {
      final api = OpenRouterClient(service, 'fixture-key');
      await http.runWithClient(
        () => expectLater(
          api.sendMessage('Привет', 'test-model'),
          throwsA(isA<ProviderRequestError>()
              .having((e) => e.reason, 'server reason', reason)
              .having(
                  (e) => e.toString(),
                  'displayed message',
                  allOf(contains(service.label), contains('HTTP 402'),
                      contains('баланс'), isNot(contains('fixture-key'))))),
        ),
        () => MockClient((_) async => http.Response(body, 402)),
      );
    });
  }
}
