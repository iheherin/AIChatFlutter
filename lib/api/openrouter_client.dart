import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/chat_service.dart';

class OpenRouterClient {
  OpenRouterClient(this.service, this._apiKey, {String? ollamaUrl})
      : _baseUrl = service == ChatService.ollama
            ? ChatService.normalizeOllamaUrl(ollamaUrl ?? service.url)
            : service.url;
  final String _baseUrl;
  final ChatService service;
  final String _apiKey;

  Map<String, String> get _headers => {
        if (service != ChatService.ollama) 'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
        'X-Title': 'AI Chat Flutter',
      };

  Map<String, dynamic> _decode(http.Response response) {
    if (response.statusCode == 401 || response.statusCode == 403) {
      if (service == ChatService.ollama) {
        throw Exception(
            'Сервер Ollama отклонил подключение. Проверьте адрес и доступ к серверу.');
      }
      throw Exception('Доступ отклонён. Проверьте ключ и права доступа.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
          '${service.label} вернул ошибку HTTP ${response.statusCode}.');
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _get(String path) async {
    return _decode(await http
        .get(Uri.parse('$_baseUrl/$path'), headers: _headers)
        .timeout(const Duration(seconds: 20)));
  }

  Future<List<Map<String, dynamic>>> getModels() async {
    final data = await _get('models');
    final models = (data['data'] as List)
        .whereType<Map<String, dynamic>>()
        .where((model) => model['id'] is String)
        .map((model) => {...model, 'name': model['name'] ?? model['id']})
        .toList();
    models.sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
    return models;
  }

  Future<Map<String, dynamic>> sendMessage(String message, String model) async {
    return _decode(await http
        .post(
          Uri.parse('$_baseUrl/chat/completions'),
          headers: _headers,
          body: utf8.encode(jsonEncode({
            'model': model,
            'messages': [
              {'role': 'user', 'content': message}
            ],
            'max_tokens':
                const int.fromEnvironment('MAX_TOKENS', defaultValue: 1000),
            'temperature':
                double.tryParse(const String.fromEnvironment('TEMPERATURE')) ??
                    0.7,
            'stream': false,
          })),
        )
        .timeout(const Duration(minutes: 3)));
  }

  Future<String> getBalance() async {
    if (service == ChatService.ollama) return '—';
    final rubles = service == ChatService.vseGpt;
    final data = (await _get(rubles ? 'balance' : 'credits'))['data'];
    final credits =
        double.tryParse('${data[rubles ? 'credits' : 'total_credits']}');
    final usage = rubles ? 0 : double.tryParse('${data['total_usage']}');
    if (credits == null || usage == null) return '—';
    return '${(credits - usage).toStringAsFixed(2)} ${service.currency}';
  }

  String formatPricing(double price) => service == ChatService.vseGpt
      ? '${price.toStringAsFixed(3)} ₽/K'
      : '\$${(price * 1000000).toStringAsFixed(3)}/M';
}
