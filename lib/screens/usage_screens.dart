import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/chat_service.dart';
import '../providers/chat_provider.dart';

class TokenScreen extends StatelessWidget {
  const TokenScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final counts = <(String, String), int>{};
    for (final message in context.watch<ChatProvider>().messages) {
      final tokens = message.tokens;
      if (message.isUser || tokens == null) continue;
      final key = (
        message.service?.label ?? 'Провайдер неизвестен',
        message.modelId ?? 'Модель неизвестна'
      );
      counts.update(key, (n) => n + tokens, ifAbsent: () => tokens);
    }
    final rows = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final format = NumberFormat.decimalPattern('ru');
    final total = counts.values.fold(0, (a, b) => a + b);
    return Scaffold(
        appBar: AppBar(title: const Text('Токены по моделям')),
        body: rows.isEmpty
            ? const Center(child: Text('Пока нет данных о токенах.'))
            : ListView(padding: const EdgeInsets.all(16), children: [
                ListTile(
                    title: const Text('Всего токенов'),
                    trailing: Text(format.format(total))),
                const Divider(),
                for (final row in rows)
                  ListTile(
                      title: Text(row.key.$2),
                      subtitle: Text(row.key.$1),
                      trailing: Text(format.format(row.value))),
              ]));
  }
}

class SpendingScreen extends StatefulWidget {
  const SpendingScreen({super.key});
  @override
  State<SpendingScreen> createState() => _SpendingScreenState();
}

class _SpendingScreenState extends State<SpendingScreen> {
  late ChatService _selected =
      context.read<ChatProvider>().service.currency == null
          ? ChatService.openRouter
          : context.read<ChatProvider>().service;

  @override
  Widget build(BuildContext context) {
    final days = <DateTime, double>{};
    var unknownCurrency = false;
    var unknownCost = false;
    for (final message in context.watch<ChatProvider>().messages) {
      if (message.isUser) continue;
      if (message.service == null && message.cost != null) {
        unknownCurrency = true;
      }
      if (message.service != _selected) continue;
      final cost = message.cost;
      if (cost == null) {
        unknownCost = true;
        continue;
      }
      final day = DateUtils.dateOnly(message.timestamp.toLocal());
      days.update(day, (sum) => sum + cost, ifAbsent: () => cost);
    }
    final rows = days.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    final maxCost = days.values.fold(0.0, math.max);
    final format = NumberFormat('#,##0.########', 'ru');
    String amount(double value) =>
        '${format.format(value)} ${_selected.currency}';
    return Scaffold(
        appBar: AppBar(title: const Text('Расходы по дням')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          SegmentedButton<ChatService>(
              segments: [
                for (final s
                    in ChatService.values.where((s) => s.currency != null))
                  ButtonSegment(
                      value: s, label: Text('${s.label} · ${s.currency}'))
              ],
              selected: {
                _selected
              },
              showSelectedIcon: false,
              onSelectionChanged: (values) =>
                  setState(() => _selected = values.single)),
          const SizedBox(height: 24),
          if (context.watch<ChatProvider>().service == ChatService.ollama)
            const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                    'Локальные запросы Ollama не тарифицируются. Токены доступны на вкладке «Токены».')),
          if (rows.isEmpty)
            const Text('Пока нет данных о расходах.')
          else ...[
            Text('Всего  ${amount(days.values.fold(0.0, (a, b) => a + b))}',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 20),
            for (final row in rows)
              Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(spacing: 16, children: [
                          Text(DateFormat('dd.MM.yyyy').format(row.key)),
                          Text(amount(row.value))
                        ]),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                            value: maxCost == 0
                                ? 0
                                : (row.value / maxCost).clamp(0, 1).toDouble(),
                            minHeight: 10,
                            semanticsLabel:
                                'Дневные расходы ${DateFormat('dd.MM.yyyy').format(row.key)}',
                            semanticsValue: amount(row.value)),
                      ])),
          ],
          if (unknownCurrency)
            const Text(
                'В старой истории есть суммы без валюты. График учитывает только суммы с известной валютой.'),
          if (unknownCost)
            const Text(
                'Для части ответов стоимость неизвестна. Итог включает только доступные суммы.'),
        ]));
  }
}
