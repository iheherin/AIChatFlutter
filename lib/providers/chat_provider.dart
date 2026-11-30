import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import '../models/chat_service.dart';
import '../models/message.dart';
import '../models/reply_usage.dart';
import '../api/openrouter_client.dart';
import '../services/database_service.dart';
import '../services/analytics_service.dart';

class ChatProvider with ChangeNotifier {
  final DatabaseService _db;
  final _analytics = AnalyticsService();
  final _storage = const FlutterSecureStorage();
  final _messages = <ChatMessage>[];
  final _debugLogs = <String>[];
  final _keys = <ChatService, String>{};
  final OpenRouterClient Function(ChatService, String, {String? ollamaUrl})
      _makeClient;
  String _ollamaUrl = ChatService.ollama.url;
  ChatService _service = ChatService.openRouter;
  OpenRouterClient? _api;
  List<Map<String, dynamic>> _availableModels = [];
  String? _currentModel;
  String _balance = '—';
  bool _isLoading = false;
  bool _initializing = true;
  String? connectionError;
  late final Future<void> ready;

  ChatProvider(
      {DatabaseService? database,
      OpenRouterClient Function(ChatService, String, {String? ollamaUrl})?
          makeClient})
      : _db = database ?? DatabaseService(),
        _makeClient = makeClient ?? OpenRouterClient.new {
    ready = _initialize();
  }

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  List<Map<String, dynamic>> get availableModels => _availableModels;
  String? get currentModel => _currentModel;
  String get balance => _balance;
  bool get isLoading => _isLoading || _initializing;
  ChatService get service => _service;
  bool get configured => _api != null;
  String get ollamaUrl => _ollamaUrl;
  String savedKey(ChatService service) => _keys[service] ?? '';

  void _log(String message) {
    _debugLogs.add('${DateTime.now()}: $message');
    debugPrint(message);
  }

  Future<void> _initialize() async {
    try {
      _messages.addAll(await _db.getMessages());
      final raw = await _storage.read(key: 'provider.settings');
      if (raw != null) {
        final settings = jsonDecode(raw) as Map;
        _ollamaUrl = settings['ollamaUrl'] as String? ?? ChatService.ollama.url;
        _service =
            ChatService.fromName(settings['active']) ?? ChatService.openRouter;
        for (final service in ChatService.values) {
          final key = settings[service.name] as String?;
          if (key != null) _keys[service] = key;
        }
      }
      await _connect();
    } catch (e) {
      connectionError = 'Не удалось загрузить настройки. $e';
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<void> configure(ChatService service, String rawKey,
      {String? ollamaUrl}) async {
    if (isLoading) return;
    final key = rawKey.trim();
    final url = service == ChatService.ollama
        ? ChatService.normalizeOllamaUrl(ollamaUrl ?? _ollamaUrl)
        : _ollamaUrl;
    _isLoading = true;
    notifyListeners();
    try {
      final keys = {..._keys, if (service != ChatService.ollama) service: key};
      await _storage.write(
          key: 'provider.settings',
          value: jsonEncode({
            'active': service.name,
            'ollamaUrl': url,
            for (final entry in keys.entries) entry.key.name: entry.value,
          }));
      if (service != ChatService.ollama) _keys[service] = key;
      _ollamaUrl = url;
      _service = service;
      await _connect();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _connect() async {
    final key = savedKey(service);
    _api = service == ChatService.ollama
        ? _makeClient(service, '', ollamaUrl: _ollamaUrl)
        : key.isEmpty
            ? null
            : _makeClient(service, key);
    _currentModel = null;
    _balance = '—';
    _availableModels = [];
    connectionError = null;
    final api = _api;
    if (api == null) return;
    try {
      _availableModels = await api.getModels();
      if (_availableModels.isEmpty) {
        throw Exception(service == ChatService.ollama
            ? 'В Ollama нет моделей. Скачайте модель на компьютере и снова нажмите «Сохранить».'
            : 'Список моделей пуст.');
      }
      _currentModel = _availableModels.first['id'] as String;
      if (service != ChatService.ollama) await _loadBalance(api);
    } catch (e) {
      connectionError = 'Не удалось загрузить модели. $e';
    }
  }

  Future<void> _loadBalance(OpenRouterClient api) async {
    try {
      _balance = await api.getBalance();
    } catch (_) {
      _balance = '—';
    }
  }

  Future<void> sendMessage(String content, {bool trackAnalytics = true}) async {
    final modelId = _currentModel;
    final api = _api;
    if (content.trim().isEmpty || modelId == null || api == null || isLoading) {
      return;
    }
    final user = ChatMessage(
        content: content, isUser: true, modelId: modelId, service: service);
    _isLoading = true;
    _messages.add(user);
    notifyListeners();
    try {
      await _db.saveMessage(user);
      final timer = Stopwatch()..start();
      final response = await api.sendMessage(content, modelId);
      if (response['error'] != null) throw Exception(response['error']);
      final text = response['choices'][0]['message']['content'] as String;
      final model = _availableModels.firstWhere((m) => m['id'] == modelId);
      final usage = ReplyUsage.fromResponse(
          service, response['usage'] as Map?, model['pricing'] as Map?);
      final actualModel = response['model'] as String? ?? modelId;
      if (trackAnalytics) {
        _analytics.trackMessage(
            model: actualModel,
            messageLength: content.length,
            responseTime: timer.elapsedMilliseconds / 1000,
            tokensUsed: usage.tokens ?? 0);
      }
      final reply = ChatMessage(
          content: text,
          isUser: false,
          modelId: actualModel,
          service: service,
          tokens: usage.tokens,
          cost: usage.cost);
      _messages.add(reply);
      await _db.saveMessage(reply);
      if (service != ChatService.ollama) await _loadBalance(api);
    } catch (e) {
      _log('Ошибка отправки: $e');
      final error =
          ChatMessage(content: 'Ошибка: $e', isUser: false, modelId: modelId);
      _messages.add(error);
      await _db.saveMessage(error);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setCurrentModel(String modelId) {
    if (isLoading) return;
    _currentModel = modelId;
    notifyListeners();
  }

  Future<void> clearHistory() async {
    if (isLoading) return;
    _isLoading = true;
    notifyListeners();
    try {
      await _db.clearHistory();
      _messages.clear();
      _analytics.clearData();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Метод экспорта логов
  Future<String> exportLogs() async {
    // Получение директории для сохранения файла
    final directory = await getApplicationDocumentsDirectory();
    // Генерация имени файла с текущей датой и временем
    final now = DateTime.now();
    final fileName =
        'chat_logs_${now.year}${now.month}${now.day}_${now.hour}${now.minute}${now.second}.txt';
    // Создание файла
    final file = File('${directory.path}/$fileName');

    // Создание буфера для записи логов
    final buffer = StringBuffer();
    buffer.writeln('=== Debug Logs ===\n');
    // Запись всех логов
    for (final log in _debugLogs) {
      buffer.writeln(log);
    }

    buffer.writeln('\n=== Chat Logs ===\n');
    // Запись времени генерации
    buffer.writeln('Generated: ${now.toString()}\n');

    // Запись всех сообщений
    for (final message in _messages) {
      buffer.writeln('${message.isUser ? "User" : "AI"} (${message.modelId}):');
      buffer.writeln(message.content);
      // Запись количества токенов, если есть
      if (message.tokens != null) {
        buffer.writeln('Tokens: ${message.tokens}');
      }
      // Запись времени сообщения
      buffer.writeln('Time: ${message.timestamp}');
      buffer.writeln('---\n');
    }

    // Запись содержимого в файл
    await file.writeAsString(buffer.toString());
    // Возвращение пути к файлу
    return file.path;
  }

  // Метод экспорта сообщений в формате JSON
  Future<String> exportMessagesAsJson() async {
    // Получение директории для сохранения файла
    final directory = await getApplicationDocumentsDirectory();
    // Генерация имени файла с текущей датой и временем
    final now = DateTime.now();
    final fileName =
        'chat_history_${now.year}${now.month}${now.day}_${now.hour}${now.minute}${now.second}.json';
    // Создание файла
    final file = File('${directory.path}/$fileName');

    // Преобразование сообщений в JSON
    final List<Map<String, dynamic>> messagesJson =
        _messages.map((message) => message.toJson()).toList();

    // Запись JSON в файл
    await file.writeAsString(jsonEncode(messagesJson));
    // Возвращение пути к файлу
    return file.path;
  }

  String formatPricing(double pricing) {
    return _api?.formatPricing(pricing) ?? '—';
  }

  // Метод экспорта истории
  Future<Map<String, dynamic>> exportHistory() async {
    // Получение статистики из базы данных
    final dbStats = await _db.getStatistics();
    // Получение статистики аналитики
    final analyticsStats = _analytics.getStatistics();
    // Получение данных сессий
    final sessionData = _analytics.exportSessionData();
    // Получение эффективности моделей
    final modelEfficiency = _analytics.getModelEfficiency();
    // Получение статистики времени ответа
    final responseTimeStats = _analytics.getResponseTimeStats();
    // Получение статистики длины сообщений
    final messageLengthStats = _analytics.getMessageLengthStats();

    // Возвращение всех данных в виде Map
    return {
      'database_stats': dbStats,
      'analytics_stats': analyticsStats,
      'session_data': sessionData,
      'model_efficiency': modelEfficiency,
      'response_time_stats': responseTimeStats,
      'message_length_stats': messageLengthStats,
    };
  }
}
