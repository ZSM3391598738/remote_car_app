import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'data/services/connection_manager.dart';
import 'features/control/control_provider.dart';
import 'features/home/home_shell.dart';
import 'features/map/map_view_provider.dart';
import 'features/settings/settings_provider.dart';
import 'features/telemetry/telemetry_provider.dart';

/// 根组件：把「设置」与「连接管理器」注入 Provider 树。
///
/// 装配顺序说明：
/// - [SettingsProvider] 在 `main()` 里创建并已 `load()`，这里用 `.value` 注入
/// - [ConnectionManager] 用它读到的地址与模式初始化，负责 Mock / WebSocket 的实际装配
/// - Telemetry / Control 两个 Provider 只依赖管理器，不关心底层是哪种数据源
class RemoteCarApp extends StatefulWidget {
  const RemoteCarApp({super.key, required this.settings});

  final SettingsProvider settings;

  @override
  State<RemoteCarApp> createState() => _RemoteCarAppState();
}

class _RemoteCarAppState extends State<RemoteCarApp> {
  /// 连接管理器只创建一次：避免重建 Widget 时把连接/定时器反复拉起
  late final ConnectionManager _connection = ConnectionManager(
    host: widget.settings.host,
    port: widget.settings.port,
    mode: widget.settings.mode,
  );

  @override
  void dispose() {
    _connection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: <SingleChildWidget>[
        ChangeNotifierProvider<SettingsProvider>.value(value: widget.settings),
        ChangeNotifierProvider<ConnectionManager>.value(value: _connection),
        ChangeNotifierProvider<TelemetryProvider>(
          create: (_) => TelemetryProvider(connection: _connection),
        ),
        // 地图视图状态（车辆 GCJ02 位置 / 5 分钟轨迹 / 是否跟随），
        // 依赖上面已经就位的 TelemetryProvider
        ChangeNotifierProvider<MapViewProvider>(
          create: (BuildContext context) => MapViewProvider(
            telemetry: context.read<TelemetryProvider>(),
          ),
        ),
        ChangeNotifierProvider<ControlProvider>(
          create: (_) => ControlProvider(connection: _connection),
        ),
      ],
      child: MaterialApp(
        title: '遥控车',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        home: const HomeShell(),
      ),
    );
  }
}
