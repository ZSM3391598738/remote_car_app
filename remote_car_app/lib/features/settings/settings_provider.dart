import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import '../../data/models/connection_state.dart';

/// 连接设置（IP / 端口 / 数据源模式），用 shared_preferences 持久化。
///
/// 设计要点：
/// - IP 不写死在界面代码里，全部从这里读
/// - [load] 在 `main()` 里 await 一次，App 启动就带上次的配置
/// - 读写失败不抛给 UI（本地存储异常不该让 App 起不来），但会打日志
class SettingsProvider extends ChangeNotifier {
  SettingsProvider({SharedPreferences? prefs}) : _prefs = prefs;

  static const String _keyHost = 'ws_host';
  static const String _keyPort = 'ws_port';
  static const String _keyMode = 'link_mode';

  SharedPreferences? _prefs;

  String _host = AppConfig.defaultHost;
  int _port = AppConfig.defaultPort;
  LinkMode _mode = LinkMode.mock;

  String get host => _host;

  int get port => _port;

  /// 上次使用的数据源模式（模拟 / 真实）
  LinkMode get mode => _mode;

  /// 拼好的 WebSocket 地址，设置页与状态栏展示用
  String get wsUrl => 'ws://$_host:$_port${AppConfig.wsPath}';

  /// 启动时读取本地配置。失败时保持默认值，不阻断启动。
  Future<void> load() async {
    try {
      final SharedPreferences prefs = _prefs ??= await SharedPreferences.getInstance();
      _host = prefs.getString(_keyHost) ?? AppConfig.defaultHost;
      _port = prefs.getInt(_keyPort) ?? AppConfig.defaultPort;

      final String? savedMode = prefs.getString(_keyMode);
      _mode = LinkMode.values.firstWhere(
        (LinkMode m) => m.name == savedMode,
        orElse: () => LinkMode.mock,
      );
      notifyListeners();
    } catch (error) {
      debugPrint('[Settings] 读取本地配置失败，使用默认值: $error');
    }
  }

  /// 保存 IP / 端口。返回 false 表示输入不合法（由设置页提示）。
  Future<bool> save({required String host, required int port}) async {
    final String nextHost = host.trim();
    if (nextHost.isEmpty || port <= 0 || port > 65535) {
      return false;
    }

    _host = nextHost;
    _port = port;
    notifyListeners();

    await _persist(() async {
      final SharedPreferences prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setString(_keyHost, _host);
      await prefs.setInt(_keyPort, _port);
    });
    return true;
  }

  /// 记住当前数据源模式，下次启动沿用
  Future<void> saveMode(LinkMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();

    await _persist(() async {
      final SharedPreferences prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setString(_keyMode, mode.name);
    });
  }

  /// 恢复默认占位地址（不影响模式）
  Future<void> reset() async {
    _host = AppConfig.defaultHost;
    _port = AppConfig.defaultPort;
    notifyListeners();

    await _persist(() async {
      final SharedPreferences prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setString(_keyHost, _host);
      await prefs.setInt(_keyPort, _port);
    });
  }

  Future<void> _persist(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      debugPrint('[Settings] 写入本地配置失败: $error');
    }
  }
}
