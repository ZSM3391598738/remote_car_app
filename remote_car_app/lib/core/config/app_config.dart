/// 全局常量配置。
///
/// 注意：这里**没有**写死任何业务 IP —— `defaultHost` 只是首次启动的占位默认值，
/// 真实地址由「设置页」读写（持久化在 shared_preferences 里），运行时可随时修改。
class AppConfig {
  AppConfig._();

  /// 首次启动的占位主机名（ESP32 常见 AP 网关地址），仅作默认值，实际以设置为准
  static const String defaultHost = '192.168.4.1';

  /// 首次启动的占位端口（按要求默认 81）
  static const int defaultPort = 81;

  /// WebSocket 路径，接真机时按 ESP32 固件的路由调整
  static const String wsPath = '/ws';

  /// Mock 遥测数据的推送间隔：500ms 一条
  static const Duration mockInterval = Duration(milliseconds: 500);

  /// Mock 无人小车起点坐标（上海人民广场附近，仅用于演示）
  static const double mockOriginLat = 31.230416;
  static const double mockOriginLng = 121.473701;

  // ---------------- 连接策略 ----------------

  /// 建立连接的超时时间
  static const Duration connectTimeout = Duration(seconds: 5);

  /// 超过这个时间没收到遥测 → 判定「信号丢失」
  static const Duration telemetryTimeout = Duration(seconds: 3);

  /// 指数退避起始值：1s（1 → 2 → 4 → 8 → 16 → 30 → 30 …）
  static const int backoffBaseSeconds = 1;

  /// 指数退避上限：30s
  static const int maxBackoffSeconds = 30;

  /// 协议里的固定值，改了 ESP32 端会解析失败，不要动
  static const String typeTelemetry = 'telemetry';
  static const String typeCommand = 'cmd';
  static const String actionMove = 'move';
}
