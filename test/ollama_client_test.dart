import 'dart:convert';
import 'dart:io';

import 'package:ai_chat_flutter/api/openrouter_client.dart';
import 'package:ai_chat_flutter/models/chat_service.dart';
import 'package:ai_chat_flutter/models/reply_usage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Ollama accepts a server address with or without /v1', () {
    for (final suffix in ['', '/', '/v1', '/v1/']) {
      expect(ChatService.normalizeOllamaUrl(' http://10.0.2.2:11434$suffix '),
          'http://10.0.2.2:11434/v1');
    }
    for (final invalid in [
      '',
      'localhost:11434',
      'http://server/api',
      'http://user:pass@server',
      'http://server:99999'
    ]) {
      expect(
          () => ChatService.normalizeOllamaUrl(invalid), throwsFormatException);
    }
  });

  test('Local HTTP server receives model and chat requests without a key',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final paths = <String>[];
    final auth = <String?>[];
    Map? body;
    server.listen((request) async {
      paths.add('${request.method} ${request.uri.path}');
      auth.add(request.headers.value(HttpHeaders.authorizationHeader));
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/v1/models') {
        request.response.write(jsonEncode({
          'data': [
            {'id': 'qwen2.5:0.5b'}
          ]
        }));
      } else if (request.uri.path == '/v1/chat/completions') {
        body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        request.response.write(jsonEncode({
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'Привет!'}
            }
          ],
          'usage': {
            'prompt_tokens': 7,
            'completion_tokens': 3,
            'total_tokens': 10
          },
        }));
      } else {
        request.response.statusCode = 404;
      }
      await request.response.close();
    });
    final client = OpenRouterClient(ChatService.ollama, 'unused-cloud-key',
        ollamaUrl: 'http://127.0.0.1:${server.port}');
    final models = await client.getModels();
    expect(models.single['name'], 'qwen2.5:0.5b');
    final reply = await client.sendMessage('Тест', models.single['id']);
    expect(reply['choices'][0]['message']['content'], 'Привет!');
    expect(body?['model'], 'qwen2.5:0.5b');
    expect(body?['messages'][0]['content'], 'Тест');
    expect(body?['stream'], false);
    final usage =
        ReplyUsage.fromResponse(ChatService.ollama, reply['usage'], null);
    expect(usage.tokens, 10);
    expect(usage.cost, isNull);
    await client.getBalance();
    expect(paths, ['GET /v1/models', 'POST /v1/chat/completions']);
    expect(auth, [null, null]);
  });
}
