enum ChatService {
  openRouter('OpenRouter', 'https://openrouter.ai/api/v1', 'USD'),
  vseGpt('VseGPT', 'https://api.vsegpt.ru/v1', 'RUB'),
  ollamaCloud('Ollama Cloud', 'https://ollama.com/v1', 'USD'),
  ollama('Ollama (локально)', '', null);

  const ChatService(this.label, this.url, this.currency);
  final String label;
  final String url;
  final String? currency;

  static const providers = [openRouter, vseGpt, ollamaCloud];

  static ChatService? fromName(Object? value) {
    for (final service in values) {
      if (service.name == value) return service;
    }
    return null;
  }
}
