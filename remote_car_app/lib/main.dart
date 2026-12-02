import 'package:flutter/material.dart';

import 'app.dart';
import 'features/settings/settings_provider.dart';

/// 程序入口。
///
/// 启动前先把本地设置读出来（IP / 端口 / 上次用的模式），
/// 这样 [ConnectionManager] 一创建就能用正确的地址建连，不会先用默认值连一次再改。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final SettingsProvider settings = SettingsProvider();
  try {
    await settings.load();
  } catch (error) {
    // 本地存储异常不该让 App 起不来，用默认值继续
    debugPrint('[main] 读取设置失败: $error');
  }

  runApp(RemoteCarApp(settings: settings));
}
