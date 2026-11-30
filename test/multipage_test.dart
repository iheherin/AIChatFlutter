import 'dart:convert';
import 'package:ai_chat_flutter/api/openrouter_client.dart';
import 'package:ai_chat_flutter/models/chat_service.dart';
import 'package:ai_chat_flutter/models/message.dart';
import 'package:ai_chat_flutter/models/reply_usage.dart';
import 'package:ai_chat_flutter/providers/chat_provider.dart';
import 'package:ai_chat_flutter/screens/home_screen.dart';
import 'package:ai_chat_flutter/services/database_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

class MemoryHistory extends Fake implements DatabaseService {
  final rows = <ChatMessage>[];
  @override
  Future<List<ChatMessage>> getMessages({int? limit}) async => rows.toList();
  @override
  Future<void> saveMessage(ChatMessage message) async => rows.add(message);
  @override
  Future<void> clearHistory() async => rows.clear();
}

class TestClient extends OpenRouterClient {
  TestClient(super.service, super.key);
  @override
  Future<String> getBalance() async => '10 ${service.currency}';
  @override
  Future<List<Map<String, dynamic>>> getModels() async => [
        {'id': 'model-A', 'name': 'A'}
      ];
  @override
  Future<Map<String, dynamic>> sendMessage(
          String message, String model) async =>
      {
        'choices': [
          {
            'message': {'content': 'Ответ'}
          }
        ],
        'usage': {
          'total_tokens': 10,
          'cost': service == ChatService.openRouter ? 0.2 : 7
        },
      };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('Local Ollama settings upgrade without reusing a URL or another key',
      () async {
    FlutterSecureStorage.setMockInitialValues({
      'provider.settings': jsonEncode({
        'active': 'ollama',
        'ollamaUrl': 'http://127.0.0.1:11434/v1',
        'openRouter': 'other-key'
      }),
    });
    final chat =
        ChatProvider(database: MemoryHistory(), makeClient: TestClient.new);
    await chat.ready;
    expect(chat.service, ChatService.ollamaCloud);
    expect(chat.configured, isFalse);
    expect(chat.savedKey(ChatService.ollamaCloud), isEmpty);
    expect(chat.savedKey(ChatService.openRouter), 'other-key');
    expect(ChatService.fromName('ollama')?.label, 'Ollama (локально)');
  });

  test('Reported charge takes precedence, unknown prices stay unknown', () {
    final usage = {'prompt_tokens': 10, 'completion_tokens': 20};
    final rates = {'prompt': '0.1', 'completion': '0.2'};
    expect(
        ReplyUsage.fromResponse(ChatService.openRouter, usage, rates).cost, 5);
    expect(ReplyUsage.fromResponse(ChatService.openRouter, usage, rates).tokens,
        30);
    expect(
        ReplyUsage.fromResponse(
                ChatService.vseGpt, {...usage, 'total_cost': '0'}, rates)
            .cost,
        0);
    expect(
        ReplyUsage.fromResponse(ChatService.vseGpt, usage, rates).cost, isNull);
    expect(ReplyUsage.fromResponse(ChatService.openRouter, null, null).tokens,
        isNull);
  });

  testWidgets(
      'First launch, credentials, send, model totals and daily currencies',
      (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = MemoryHistory();
    ChatProvider create() =>
        ChatProvider(database: db, makeClient: TestClient.new);
    final chat = create();
    await chat.ready;
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: chat, child: const MaterialApp(home: HomeScreen())));
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('Токены');
    expect(find.text('Пока нет данных о токенах.'), findsOneWidget);
    await tap('Настройки');
    await tester.enterText(find.byType(TextField), 'test-1');
    await tap('Сохранить');
    expect(find.text('Настройки сохранены.'), findsOneWidget);
    await tap('Чат');
    await tester.enterText(find.byType(TextField), 'Привет');
    await tester.pump();
    await tester.tap(find.byTooltip('Отправить'));
    await tester.pumpAndSettle();
    expect(chat.messages.last.content, 'Ответ');
    expect(
        find.byWidgetPredicate((w) => w is SelectableText && w.data == 'Ответ'),
        findsOneWidget);
    await tap('Настройки');
    await tap('OpenRouter');
    await tester.tap(find.text('VseGPT').last);
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
    await tester.enterText(find.byType(TextField), 'test-2');
    await tap('Сохранить');
    await chat.sendMessage('Второй запрос');
    await tester.pumpAndSettle();
    await tap('Токены');
    expect(find.text('20'), findsOneWidget);
    expect(find.text('model-A'), findsNWidgets(2));
    await tap('Расходы');
    expect(find.text('7 RUB'), findsOneWidget);
    final bar = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    final day = DateFormat('dd.MM.yyyy').format(chat.messages.last.timestamp);
    expect(bar.semanticsLabel, contains(day));
    expect(bar.semanticsValue, '7 RUB');
    await tap('OpenRouter · USD');
    expect(find.text('0,2 USD'), findsOneWidget);
    expect(find.text('7 RUB'), findsNothing);
    final restarted = create();
    await restarted.ready;
    expect(restarted.service, ChatService.vseGpt);
    expect(restarted.savedKey(ChatService.openRouter), 'test-1');
    expect(restarted.messages.length, 4);
    expect(restarted.messages[1].service, ChatService.openRouter);

    await tap('Настройки');
    await tap('VseGPT');
    await tester.tap(find.text('Ollama Cloud').last);
    await tester.pumpAndSettle();
    expect(find.text('API-ключ Ollama Cloud'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'test-cloud-key');
    await tap('Сохранить');
    expect(chat.service, ChatService.ollamaCloud);
    await chat.sendMessage('Облачный запрос');
    await tester.pumpAndSettle();
    await tap('Токены');
    expect(find.text('Ollama Cloud'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    await tap('Расходы');
    expect(find.text('7 USD'), findsOneWidget);
    final cloudSession = create();
    await cloudSession.ready;
    expect(cloudSession.service, ChatService.ollamaCloud);
    expect(cloudSession.savedKey(ChatService.ollamaCloud), 'test-cloud-key');
    expect(cloudSession.savedKey(ChatService.vseGpt), 'test-2');
  });
}
