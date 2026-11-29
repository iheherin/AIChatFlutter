import 'package:flutter/material.dart';
import 'chat_screen.dart';
import 'settings_screen.dart';
import 'usage_screens.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  void _select(int value) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _index = value);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _index, children: [
          ChatScreen(openSettings: () => _select(1)),
          if (_index == 1) const SettingsScreen() else const SizedBox.shrink(),
          if (_index == 2) const TokenScreen() else const SizedBox.shrink(),
          if (_index == 3) const SpendingScreen() else const SizedBox.shrink(),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.chat_outlined), label: 'Чат'),
            NavigationDestination(icon: Icon(Icons.tune), label: 'Настройки'),
            NavigationDestination(
                icon: Icon(Icons.data_usage), label: 'Токены'),
            NavigationDestination(
                icon: Icon(Icons.bar_chart), label: 'Расходы'),
          ],
        ),
      );
}
