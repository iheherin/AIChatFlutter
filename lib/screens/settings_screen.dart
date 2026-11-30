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
      TextEditingController(text: widget.chat.savedKey(_selected));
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
      await widget.chat.configure(_selected, _controller.text);
      if (!mounted) return;
      setState(() => _feedback = widget.chat.connectionError ??
          (_controller.text.trim().isEmpty
              ? 'Ключ удалён.'
              : 'Настройки сохранены.'));
    } catch (_) {
      if (mounted) {
        setState(() => _feedback = 'Не удалось сохранить ключ на устройстве.');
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
            for (final service in ChatService.providers)
              DropdownMenuItem(value: service, child: Text(service.label))
          ],
          onChanged: busy
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _selected = value;
                    _controller.text = widget.chat.savedKey(value);
                    _visible = false;
                    _feedback = null;
                  });
                }),
      const SizedBox(height: 24),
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
