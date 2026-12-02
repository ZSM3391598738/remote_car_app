import '../models/telemetry.dart';

/// 遥测数据来源抽象（数据层唯一出口）。
///
/// 现在由 [MockTelemetryRepository] 用定时器造数据；
/// 接真机时新增一个 `WebSocketTelemetryRepository implements TelemetryRepository`，
/// UI 与 Provider 一行都不用改。
abstract class TelemetryRepository {
  /// 遥测流（广播流，UI 侧可多处订阅）。
  /// 连接、重连、心跳这些细节都藏在实现内部，不暴露给上层。
  Stream<Telemetry> get telemetryStream;

  /// 开始接收数据：
  /// - Mock 实现 = 启动 500ms 定时器
  /// - WebSocket 实现 = 建立连接并开始监听
  Future<void> start();

  /// 停止接收（暂停但不释放资源）
  Future<void> stop();

  /// 彻底释放（取消定时器 / 关闭连接 / 关闭 Stream）
  void dispose();
}
