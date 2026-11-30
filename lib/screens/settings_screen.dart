import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/chat_service.dart';
import '../providers/chat_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    return Scaffold(
        appBar: AppBar(title: const Text('Настройки провайдера')),
        body: SafeArea(
            child: FutureBuilder<void>(
                future: chat.ready,
                builder: (_, snapshot) =>
                    snapshot.connectionState == ConnectionState.done
                        ? _SettingsForm(chat: chat)
                        : const Center(child: CircularProgressIndicator()))));
  }
}

class _SettingsForm extends StatefulWidget {
  const _SettingsForm({required this.chat});
  final ChatProvider chat;
  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  late ChatService _selected = widget.chat.service;
  late final _controller =
      TextEditingController(text: _initialValue(_selected));
  String _initialValue(ChatService service) => service == ChatService.ollama
      ? widget.chat.ollamaUrl
      : widget.chat.savedKey(service);
  bool _visible = false;
  String? _feedback;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _feedback = null);
    try {
      final local = _selected == ChatService.ollama;
      await widget.chat.configure(_selected, local ? '' : _controller.text,
          ollamaUrl: local ? _controller.text : null);
      if (!mounted) return;
      setState(() => _feedback = widget.chat.connectionError ??
          (local
              ? 'Подключено к Ollama. Выберите модель в чате.'
              : _controller.text.trim().isEmpty
                  ? 'Ключ удалён.'
                  : 'Настройки сохранены.'));
    } on FormatException catch (e) {
      if (mounted) setState(() => _feedback = e.message);
    } catch (_) {
      if (mounted) {
        setState(
            () => _feedback = 'Не удалось сохранить настройки на устройстве.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.chat.isLoading;
    return ListView(padding: const EdgeInsets.all(20), children: [
      DropdownButtonFormField<ChatService>(
          value: _selected,
          decoration: const InputDecoration(labelText: 'Провайдер'),
          items: [
            for (final service in ChatService.values)
              DropdownMenuItem(value: service, child: Text(service.label))
          ],
          onChanged: busy
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _selected = value;
                    _controller.text = _initialValue(value);
                    _visible = false;
                    _feedback = null;
                  });
                }),
      const SizedBox(height: 24),
      if (_selected == ChatService.ollama)
        TextField(
          controller: _controller,
          enabled: !busy,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
              labelText: 'Адрес сервера Ollama',
              helperText:
                  'По Wi-Fi укажите IP компьютера. Для эмулятора Android — http://10.0.2.2:11434.',
              helperMaxLines: 3),
        )
      else
        TextField(
            controller: _controller,
            enabled: !busy,
            obscureText: !_visible,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
                labelText: 'API-ключ ${_selected.label}',
                helperText: 'Чтобы удалить ключ, очистите поле и сохраните.',
                helperMaxLines: 2,
                suffixIcon: IconButton(
                    tooltip: _visible ? 'Скрыть ключ' : 'Показать ключ',
                    onPressed: () => setState(() => _visible = !_visible),
                    icon: Icon(
                        _visible ? Icons.visibility_off : Icons.visibility)))),
      const SizedBox(height: 24),
      FilledButton(
          onPressed: busy ? null : _save, child: const Text('Сохранить')),
      if (busy) const LinearProgressIndicator(),
      if (_feedback != null)
        Padding(
            padding: const EdgeInsets.only(top: 16), child: Text(_feedback!)),
    ]);
  }
}
