import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/config/app_config.dart';
import '../models/connection_state.dart';

/// 一次连接状态变化事件。
///
/// 除了状态本身，还带上重连信息，UI 才能显示「第 N 次重连 · 约 X 秒后重试」。
class WsStatusEvent {
  const WsStatusEvent({
    required this.status,
    this.attempt = 0,
    this.retryIn,
  });

  final ConnectionStatus status;

  /// 已失败次数（进入 connected 后归零）
  final int attempt;

  /// 下次重连的等待时间（仅 error 状态有值）
  final Duration? retryIn;

  @override
  String toString() => 'WsStatusEvent(${status.name}, attempt: $attempt, retryIn: $retryIn)';
}

/// WebSocket 传输层服务：**只负责建连 / 断开 / 自动重连 / 收发字符串帧**。
///
/// 分层职责（重要）：
/// - 本类：不知道 telemetry、cmd 这些业务字段，只搬运 `String` 帧
/// - `WsTelemetryRepository` / `WsCommandSender`：负责 JSON 解析与序列化
/// - UI：完全看不到本类，也看不到 `WebSocketChannel`
///
/// 重连策略：指数退避 1s → 2s → 4s → 8s → 16s → 30s（上限 30s），连上后计数归零。
class WsService {
  WsService({
    required this.url,
    this.connectTimeout = AppConfig.connectTimeout,
  });

  /// 形如 ws://192.168.4.1:81/ws（来自设置页，代码里不写死）
  final String url;

  /// 建连超时
  final Duration connectTimeout;

  final StreamController<String> _frames = StreamController<String>.broadcast();
  final StreamController<WsStatusEvent> _statuses =
      StreamController<WsStatusEvent>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _retryTimer;

  ConnectionStatus _status = ConnectionStatus.disconnected;
  int _attempt = 0;
  bool _closedByUser = false;
  bool _disposed = false;

  /// 收到的原始文本帧（Repository 从这里取）
  Stream<String> get frames => _frames.stream;

  /// 状态变化流
  Stream<WsStatusEvent> get statusStream => _statuses.stream;

  ConnectionStatus get status => _status;

  int get attempt => _attempt;

  // ---------------- 连接 ----------------

  /// 建连。幂等：已在 connecting/connected 时直接返回。
  Future<void> connect() async {
    if (_disposed) return;
    if (_status == ConnectionStatus.connecting ||
        _status == ConnectionStatus.connected) {
      return;
    }

    _closedByUser = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    _emit(ConnectionStatus.connecting, attempt: _attempt);

    WebSocketChannel? channel;
    try {
      channel = WebSocketChannel.connect(Uri.parse(url));
      // ready 才是真正的握手结果，失败会在这里抛出
      await channel.ready.timeout(connectTimeout);

      if (_disposed || _closedByUser) {
        await _safeClose(channel);
        return;
      }

      _channel = channel;
      _attempt = 0;
      _emit(ConnectionStatus.connected);

      await _sub?.cancel();
      _sub = channel.stream.listen(
        _onFrame,
        onDone: _onClosed,
        onError: _onError,
        cancelOnError: true,
      );
      debugPrint('[WS] 已连接 $url');
    } catch (error) {
      debugPrint('[WS] 连接失败: $error');
      _channel = null;
      if (channel != null) await _safeClose(channel);
      _scheduleRetry();
    }
  }

  // ---------------- 发送 ----------------

  /// 发送一帧文本。未连接时抛异常，调用方（Repository）负责转成业务错误。
  void sendRaw(String text) {
    final WebSocketChannel? channel = _channel;
    if (channel == null || _status != ConnectionStatus.connected) {
      throw StateError('WebSocket 未连接，指令未发送');
    }
    channel.sink.add(text);
  }

  // ---------------- 断开 / 释放 ----------------

  /// 主动断开（不再自动重连）
  Future<void> disconnect() async {
    _closedByUser = true;
    _retryTimer?.cancel();
    _retryTimer = null;

    final WebSocketChannel? channel = _channel;
    _channel = null;
    await _sub?.cancel();
    _sub = null;
    if (channel != null) await _safeClose(channel);

    if (!_disposed) _emit(ConnectionStatus.disconnected);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _closedByUser = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _sub?.cancel();
    _sub = null;
    final WebSocketChannel? channel = _channel;
    _channel = null;
    if (channel != null) channel.sink.close();
    _frames.close();
    _statuses.close();
  }

  // ---------------- 内部 ----------------

  void _onFrame(dynamic data) {
    if (_disposed || _frames.isClosed) return;
    String? text;
    if (data is String) {
      text = data;
    } else if (data is List<int>) {
      // 硬件如果发二进制帧，按 UTF-8 解出来
      text = utf8.decode(data, allowMalformed: true);
    }
    if (text == null) return;
    _frames.add(text);
  }

  void _onClosed() {
    if (_disposed) return;
    _channel = null;
    if (_closedByUser) {
      _emit(ConnectionStatus.disconnected);
      return;
    }
    debugPrint('[WS] 连接断开，进入自动重连');
    _scheduleRetry();
  }

  void _onError(Object error) {
    debugPrint('[WS] 传输层异常: $error');
    _onClosed();
  }

  /// 安排下一次重连（指数退避）
  void _scheduleRetry() {
    if (_disposed || _closedByUser) return;
    final Duration delay = _backoff(_attempt);
    _attempt++;
    _emit(ConnectionStatus.error, attempt: _attempt, retryIn: delay);

    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (_disposed || _closedByUser) return;
      unawaited(connect());
    });
  }

  /// 1s → 2s → 4s → 8s → 16s → 30s → 30s …
  Duration _backoff(int attempt) {
    final int exponent = attempt > 5 ? 5 : attempt;
    final int rawSeconds = AppConfig.backoffBaseSeconds * (1 << exponent);
    final int seconds = rawSeconds.clamp(
      AppConfig.backoffBaseSeconds,
      AppConfig.maxBackoffSeconds,
    ).toInt();
    return Duration(seconds: seconds);
  }

  void _emit(ConnectionStatus status, {int attempt = 0, Duration? retryIn}) {
    _status = status;
    if (_statuses.isClosed) return;
    _statuses.add(WsStatusEvent(status: status, attempt: attempt, retryIn: retryIn));
  }

  Future<void> _safeClose(WebSocketChannel channel) async {
    try {
      await channel.sink.close();
    } catch (_) {
      // 关闭失败无需处理（对端可能已消失）
    }
  }
}
