/// 连接状态机（UI 与数据层共用的唯一状态定义）。
///
/// 四态严格对应需求：disconnected / connecting / connected / error。
/// 注意：「信号丢失」（3 秒没收到遥测）不在这四态里 —— 它是连接仍在、但数据断流的
/// 独立标记（`ConnectionManager.signalLost`），避免把两个维度混成一个状态。
enum ConnectionStatus {
  /// 未连接 / 已主动断开
  disconnected('未连接'),

  /// 正在建连（含首次连接与重连尝试）
  connecting('连接中'),

  /// 已连接，可收发
  connected('已连接'),

  /// 连接异常（失败 / 断开），等待指数退避重连
  error('连接异常');

  const ConnectionStatus(this.label);

  /// 中文显示文案（仅用于 UI 展示，不参与协议）
  final String label;
}

/// 数据源模式：Mock 模拟 / 真实 ESP32。
enum LinkMode {
  mock('模拟'),
  real('真实');

  const LinkMode(this.label);

  final String label;
}
