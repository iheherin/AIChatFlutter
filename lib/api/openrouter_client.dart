import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/chat_service.dart';

class ProviderAccessDenied implements Exception {
  @override
  String toString() => 'Доступ отклонён. Проверьте ключ и права доступа.';
}

class ProviderRequestError implements Exception {
  ProviderRequestError(this.service, this.statusCode, this.reason);
  final ChatService service;
  final int statusCode;
  final String? reason;

  @override
  String toString() {
    final hint = statusCode == 402
        ? 'Проверьте баланс и доступ к модели в кабинете провайдера.'
        : 'Провайдер отклонил запрос.';
    return '${service.label} (HTTP $statusCode). $hint${reason == null ? '' : '\n$reason'}';
  }
}

class OpenRouterClient {
  OpenRouterClient(this.service, this._apiKey);
  final ChatService service;
  final String _apiKey;

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
        'X-Title': 'AI Chat Flutter',
      };

  Map<String, dynamic> _decode(http.Response response) {
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw ProviderAccessDenied();
    }
    if (response.statusCode == 400 || response.statusCode == 402) {
      throw ProviderRequestError(
          service, response.statusCode, _errorReason(response));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
          '${service.label} вернул ошибку HTTP ${response.statusCode}.');
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  String? _errorReason(http.Response response) {
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map) return null;
      final error = data['error'];
      final reason = (error is Map ? error['message'] : error) ??
          data['message'] ??
          data['detail'];
      if (reason is! String || reason.trim().isEmpty) return null;
      final redacted =
          _apiKey.isEmpty ? reason : reason.replaceAll(_apiKey, '[скрыто]');
      final line = redacted.trim().replaceAll(RegExp(r'\s+'), ' ');
      return line.length <= 400 ? line : '${line.substring(0, 400)}…';
    } on FormatException {
      return null;
    }
  }

  Future<Map<String, dynamic>> _get(String path) async {
    return _decode(await http
        .get(Uri.parse('${service.url}/$path'), headers: _headers)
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
          Uri.parse('${service.url}/chat/completions'),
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
    if (service == ChatService.ollamaCloud) {
      final balance = _decode(await http
          .get(Uri.https('ollama.com', '/api/balance'), headers: _headers)
          .timeout(const Duration(seconds: 20)));
      final included = balance['included']?['balance_usd'] as num?;
      final purchased = balance['purchased']?['balance_usd'] as num?;
      if (included == null || purchased == null) return '—';
      return '${(included + purchased).toStringAsFixed(2)} USD';
    }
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
