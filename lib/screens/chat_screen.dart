import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/chat_provider.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.openSettings});
  final VoidCallback openSettings;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send(ChatProvider chat) {
    final text = _controller.text.trim();
    if (text.isEmpty || chat.isLoading || chat.currentModel == null) return;
    _controller.clear();
    chat.sendMessage(text);
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final messages = chat.messages;
    final canSend = !chat.isLoading && chat.currentModel != null;
    return Scaffold(
        appBar: AppBar(title: const Text('AI Chat'), actions: [
          if (chat.configured && chat.service.currency != null)
            Tooltip(
                message: 'Баланс ${chat.service.label}',
                child: Text(chat.balance)),
          _buildMenuButton(context),
        ]),
        body: SafeArea(
            child: Column(children: [
          if (chat.availableModels.isNotEmpty)
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: chat.currentModel,
                  onChanged: chat.isLoading
                      ? null
                      : (id) {
                          if (id != null) chat.setCurrentModel(id);
                        },
                  items: [
                    for (final model in chat.availableModels)
                      DropdownMenuItem(
                          value: model['id'] as String,
                          child: Tooltip(
                              message: _modelDetails(chat, model),
                              child: Text(model['name'] as String,
                                  overflow: TextOverflow.ellipsis)))
                  ],
                )),
          if (chat.isLoading) const LinearProgressIndicator(),
          if (!chat.isLoading &&
              (!chat.configured || chat.connectionError != null))
            ListTile(
                title: Text(chat.connectionError ??
                    'Выберите провайдера в настройках для первого сообщения.'),
                trailing: IconButton(
                    tooltip: 'Настроить провайдера',
                    onPressed: widget.openSettings,
                    icon: const Icon(Icons.tune))),
          Expanded(
              child: messages.isEmpty
                  ? const Center(child: Text('Здесь появятся сообщения'))
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(12),
                      itemCount: messages.length,
                      itemBuilder: (context, reversed) {
                        final i = messages.length - 1 - reversed;
                        final message = messages[i];
                        final meta = [
                          if (message.tokens != null) '${message.tokens} ток.',
                          if (message.cost != null)
                            '${message.cost!.toStringAsFixed(6)} ${message.service?.currency ?? '(валюта неизвестна)'}',
                        ];
                        return Align(
                            alignment: message.isUser
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: ConstrainedBox(
                                constraints: BoxConstraints(
                                    maxWidth: MediaQuery.sizeOf(context).width *
                                        0.83),
                                child: Card(
                                    color: message.isUser
                                        ? Theme.of(context)
                                            .colorScheme
                                            .primaryContainer
                                        : null,
                                    child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            14, 12, 10, 4),
                                        child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              SelectableText(
                                                  message.cleanContent),
                                              Wrap(
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    if (meta.isNotEmpty)
                                                      Text(meta.join(' · '),
                                                          style:
                                                              Theme.of(context)
                                                                  .textTheme
                                                                  .bodySmall),
                                                    IconButton(
                                                        iconSize: 16,
                                                        tooltip: 'Копировать',
                                                        icon: const Icon(
                                                            Icons.copy),
                                                        onPressed: () {
                                                          final copy = !message
                                                                      .isUser &&
                                                                  i > 0 &&
                                                                  messages[
                                                                          i - 1]
                                                                      .isUser
                                                              ? '${messages[i - 1].cleanContent}\n\n${message.cleanContent}'
                                                              : message
                                                                  .cleanContent;
                                                          Clipboard.setData(
                                                              ClipboardData(
                                                                  text: copy));
                                                          ScaffoldMessenger.of(
                                                                  context)
                                                              .showSnackBar(
                                                                  const SnackBar(
                                                                      content: Text(
                                                                          'Текст скопирован')));
                                                        }),
                                                  ]),
                                            ])))));
                      })),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: [
                Expanded(
                    child: TextField(
                        controller: _controller,
                        onSubmitted: (_) => _send(chat),
                        decoration: const InputDecoration(
                            hintText: 'Введите сообщение…'))),
                ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _controller,
                    builder: (_, value, __) => IconButton(
                        tooltip: 'Отправить',
                        icon: const Icon(Icons.send),
                        onPressed: canSend && value.text.trim().isNotEmpty
                            ? () => _send(chat)
                            : null)),
              ])),
        ])));
  }

  String _modelDetails(ChatProvider chat, Map<String, dynamic> model) {
    if (chat.service.currency == null) return 'Модель сервера Ollama';
    String rate(String field) {
      final price = double.tryParse('${model['pricing']?[field]}');
      return price == null ? '—' : chat.formatPricing(price);
    }

    return 'Вход: ${rate('prompt')} · Выход: ${rate('completion')}\nКонтекст: ${model['context_length'] ?? '—'}';
  }

  Widget _buildMenuButton(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, color: Colors.white, size: 16),
      color: const Color(0xFF333333),
      onSelected: (String choice) async {
        final chatProvider = context.read<ChatProvider>();
        switch (choice) {
          case 'export':
            final path = await chatProvider.exportMessagesAsJson();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('История сохранена в: $path',
                      style: const TextStyle(fontSize: 12)),
                  backgroundColor: Colors.green,
                ),
              );
            }
            break;
          case 'logs':
            final path = await chatProvider.exportLogs();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Логи сохранены в: $path',
                      style: const TextStyle(fontSize: 12)),
                  backgroundColor: Colors.green,
                ),
              );
            }
            break;
          case 'clear':
            if (chatProvider.isLoading) return;
            _showClearHistoryDialog(context);
            break;
        }
      },
      itemBuilder: (BuildContext context) => [
        const PopupMenuItem<String>(
          value: 'export',
          height: 40,
          child: Text('Экспорт истории',
              style: TextStyle(color: Colors.white, fontSize: 12)),
        ),
        const PopupMenuItem<String>(
          value: 'logs',
          height: 40,
          child: Text('Скачать логи',
              style: TextStyle(color: Colors.white, fontSize: 12)),
        ),
        const PopupMenuItem<String>(
          value: 'clear',
          height: 40,
          child: Text('Очистить историю',
              style: TextStyle(color: Colors.white, fontSize: 12)),
        ),
      ],
    );
  }

  void _showClearHistoryDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF333333),
          title: const Text(
            'Очистить историю',
            style: TextStyle(color: Colors.white, fontSize: 14),
          ),
          content: const Text(
            'Вы уверены? Это действие нельзя отменить.',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Отмена', style: TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed: () {
                context.read<ChatProvider>().clearHistory();
                Navigator.of(context).pop();
              },
              child: const Text(
                'Очистить',
                style: TextStyle(color: Colors.red, fontSize: 12),
              ),
            ),
          ],
        );
      },
    );
  }
}
