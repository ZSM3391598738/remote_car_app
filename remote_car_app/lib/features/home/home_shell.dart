import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/services/connection_manager.dart';
import '../control/control_page.dart';
import '../control/widgets/connection_indicator.dart';
import '../map/map_page.dart';
import '../settings/settings_page.dart';

/// 主框架：底部两个 Tab（地图 / 控制）+ 顶部栏（连接状态 + 设置入口）
///
/// 用 IndexedStack 而不是每次重建页面：切 Tab 时两页的状态（滚动位置、滑块）都保留。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const List<String> _titles = <String>['地图', '控制'];

  @override
  Widget build(BuildContext context) {
    final ConnectionManager connection = context.watch<ConnectionManager>();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: <Widget>[
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: const Color(0x1A35D0A5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.sports_esports_outlined, size: 16, color: AppTheme.accent),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  _titles[_index],
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Text(
                  'ESP32 遥控车',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                ),
              ],
            ),
          ],
        ),
        actions: <Widget>[
          // 顶部状态胶囊：圆点 + 模式/状态，详情在控制页
          _StatusPill(connection: connection),
          IconButton(
            tooltip: '连接设置',
            icon: const Icon(Icons.settings_outlined, size: 20),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: const <Widget>[MapPage(), ControlPage()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int index) => setState(() => _index = index),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: '地图',
          ),
          NavigationDestination(
            icon: Icon(Icons.gamepad_outlined),
            selectedIcon: Icon(Icons.gamepad),
            label: '控制',
          ),
        ],
      ),
    );
  }
}

/// 顶部栏的状态小胶囊
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.connection});

  final ConnectionManager connection;

  @override
  Widget build(BuildContext context) {
    final Color color = connection.isMock
        ? AppTheme.warning
        : connectionStatusColor(connection.status);
    final String text = connection.isMock ? '模拟' : connection.status.label;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
