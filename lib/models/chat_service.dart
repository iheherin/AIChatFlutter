enum ChatService {
  openRouter('OpenRouter', 'https://openrouter.ai/api/v1', 'USD'),
  vseGpt('VseGPT', 'https://api.vsegpt.ru/v1', 'RUB'),
  ollama('Ollama', 'http://127.0.0.1:11434/v1', null);

  const ChatService(this.label, this.url, this.currency);
  final String label;
  final String url;
  final String? currency;

  static String normalizeOllamaUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !{'', '/', '/v1', '/v1/'}.contains(uri.path) ||
        uri.port < 1 ||
        uri.port > 65535) {
      throw const FormatException(
          'Введите адрес сервера, например http://192.168.1.20:11434');
    }
    return uri.replace(path: '/v1').toString();
  }

  static ChatService? fromName(Object? value) {
    for (final service in values) {
      if (service.name == value) return service;
    }
    return null;
  }
}
