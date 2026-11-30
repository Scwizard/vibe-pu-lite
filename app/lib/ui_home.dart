import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_campus.dart';
import 'ui_mine.dart';
import 'ui_second.dart';

/// Main shell: 3 tabs — 第二课堂 / 校园生活 / 我的
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  void _switchTab(int i) {
    setState(() => _tab = i);
    // auth check on every tab switch (401 handled globally -> login)
    Api.ping();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          SecondClassPage(
              onOpenCampus: () => _switchTab(1)),
          const CampusLifePage(),
          const MinePage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _switchTab,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.auto_stories_outlined), selectedIcon: Icon(Icons.auto_stories), label: '第二课堂'),
          NavigationDestination(icon: Icon(Icons.school_outlined), selectedIcon: Icon(Icons.school), label: '校园生活'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: '我的'),
        ],
      ),
    );
  }
}
