import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/config/app_config.dart';
import '../models/connection_state.dart';
import '../models/telemetry.dart';
import '../repositories/command_sender.dart';
import '../repositories/mock_command_sender.dart';
import '../repositories/mock_telemetry_repository.dart';
import '../repositories/telemetry_repository.dart';
import '../repositories/ws_command_sender.dart';
import '../repositories/ws_telemetry_repository.dart';
import 'ws_service.dart';

/// 连接管理器 —— 数据层对 UI 的唯一门面。
///
/// 它把三件事收敛到一处：
/// 1. **模式切换**：模拟（Mock）⇄ 真实（WebSocket），切换时重建活跃的 Repository
/// 2. **连接状态**：把 [WsService] 的状态事件转成 UI 能直接用的四态 + 重连信息
/// 3. **信号丢失**：超过 3 秒没收到遥测就置 `signalLost`（连接还在但数据断流）
///
/// UI 只依赖本类暴露的 getter，永远接触不到 `WebSocketChannel`。
class ConnectionManager extends ChangeNotifier {
  ConnectionManager({
    required String host,
    required int port,
    LinkMode mode = LinkMode.mock,
  })  : _host = host,
        _port = port,
        _mode = mode {
    _applyMode(); // 构造时直接装配好活跃实现（不通知，此时还没监听者）
  }

  String _host;
  int _port;
  LinkMode _mode;

  ConnectionStatus _status = ConnectionStatus.disconnected;
  bool _signalLost = false;
  int _reconnectAttempt = 0;
  Duration? _nextRetryIn;
  DateTime? _lastTelemetryAt;
  bool _disposed = false;

  Timer? _watchdog;
  StreamSubscription<WsStatusEvent>? _statusSub;
  StreamSubscription<Telemetry>? _telemetrySub;

  // 真实模式资源（懒创建，切走时释放）
  WsService? _wire;
  WsTelemetryRepository? _wireTelemetry;
  WsCommandSender? _wireCommand;

  // 模拟模式资源（长驻，切走时只停不销毁）
  MockTelemetryRepository? _mockTelemetry;
  MockCommandSender? _mockCommand;

  TelemetryRepository? _activeTelemetry;
  CommandSender? _activeCommand;

  // ---------------- 对外只读状态 ----------------

  LinkMode get mode => _mode;

  bool get isMock => _mode == LinkMode.mock;

  String get host => _host;

  int get port => _port;

  /// 当前要连的地址，形如 ws://192.168.4.1:81/ws
  String get endpoint => 'ws://$_host:$_port${AppConfig.wsPath}';

  ConnectionStatus get status => _status;

  /// 超过 3 秒没收到遥测（仅真实模式会置位）
  bool get signalLost => _signalLost;

  /// 当前已连续重连失败次数（成功连接后归零）
  int get reconnectAttempt => _reconnectAttempt;

  /// 下次重连等待时间（error 状态才有值）
  Duration? get nextRetryIn => _nextRetryIn;

  DateTime? get lastTelemetryAt => _lastTelemetryAt;

  /// 只有真正连上才允许发指令（重连期间按钮置灰）
  bool get canSend => _status == ConnectionStatus.connected;

  /// 当前活跃的遥测源（Provider 用它订阅）
  TelemetryRepository get telemetryRepository => _activeTelemetry!;

  /// 当前活跃的指令通道（Provider 用它发送）
  CommandSender get commandSender => _activeCommand!;

  // ---------------- 模式切换 ----------------

  /// 切换模拟 / 真实模式。
  void setMode(LinkMode mode) {
    if (_disposed || mode == _mode) return;

    _teardown();
    _mode = mode;
    _status = ConnectionStatus.disconnected;
    _signalLost = false;
    _reconnectAttempt = 0;
    _nextRetryIn = null;
    _lastTelemetryAt = null;
    _applyMode();
    notifyListeners();
  }

  /// 修改连接地址。真实模式下会立即断开旧连接并用新地址重连。
  Future<void> updateEndpoint({required String host, required int port}) async {
    if (_disposed) return;
    final bool changed = host != _host || port != _port;
    _host = host;
    _port = port;

    if (changed && _mode == LinkMode.real) {
      _teardown();
      _status = ConnectionStatus.disconnected;
      _signalLost = false;
      _reconnectAttempt = 0;
      _nextRetryIn = null;
      _applyMode();
    }
    notifyListeners();
  }

  /// 手动重试（error 状态下用户点「立即重试」）
  void retryNow() {
    if (_disposed || _mode != LinkMode.real) return;
    final WsService? wire = _wire;
    if (wire == null) return;
    unawaited(wire.connect());
  }

  // ---------------- 内部装配 ----------------

  /// 按当前模式装配活跃实现（静默，不 notify，由调用方统一通知）
  void _applyMode() {
    if (_mode == LinkMode.mock) {
      _mockTelemetry ??= MockTelemetryRepository();
      _mockCommand ??= MockCommandSender();
      _activeTelemetry = _mockTelemetry;
      _activeCommand = _mockCommand;
      _status = ConnectionStatus.connected; // 模拟模式视为已连接，按钮可用
      _reconnectAttempt = 0;
      _nextRetryIn = null;
      _signalLost = false;
      _bindTelemetryStream();
      unawaited(_mockTelemetry!.start());
    } else {
      _wire ??= WsService(url: endpoint);
      _wireTelemetry ??= WsTelemetryRepository(wire: _wire!);
      _wireCommand ??= WsCommandSender(wire: _wire!);
      _activeTelemetry = _wireTelemetry;
      _activeCommand = _wireCommand;
      _status = ConnectionStatus.connecting;
      _bindTelemetryStream();
      _statusSub ??= _wire!.statusStream.listen(_onStatusEvent);
      unawaited(_wireTelemetry!.start());
    }
  }

  void _bindTelemetryStream() {
    _telemetrySub?.cancel();
    _telemetrySub = _activeTelemetry?.telemetryStream.listen(_onTelemetry);
  }

  /// 释放当前活跃资源（切模式 / 换地址 / dispose 时调用）
  void _teardown() {
    _telemetrySub?.cancel();
    _telemetrySub = null;
    _statusSub?.cancel();
    _statusSub = null;
    _watchdog?.cancel();
    _watchdog = null;

    if (_mode == LinkMode.real) {
      _wireTelemetry?.dispose();
      _wireTelemetry = null;
      _wireCommand?.dispose();
      _wireCommand = null;
      _wire?.dispose();
      _wire = null;
    } else if (_mockTelemetry != null) {
      unawaited(_mockTelemetry!.stop());
    }

    _activeTelemetry = null;
    _activeCommand = null;
  }

  // ---------------- 事件处理 ----------------

  void _onTelemetry(Telemetry telemetry) {
    if (_disposed) return;
    _lastTelemetryAt = DateTime.now();

    // 收到数据就重置看门狗
    _watchdog?.cancel();
    _watchdog = null;

    if (_mode == LinkMode.mock) return;

    _watchdog = Timer(AppConfig.telemetryTimeout, _markSignalLost);

    if (_signalLost) {
      _signalLost = false;
      notifyListeners();
    }
  }

  void _markSignalLost() {
    if (_disposed || _mode != LinkMode.real || _signalLost) return;
    // 已经断线的话由状态机负责提示，不重复报「信号丢失」
    if (_status != ConnectionStatus.connected) return;
    _signalLost = true;
    notifyListeners();
  }

  void _onStatusEvent(WsStatusEvent event) {
    if (_disposed) return;
    _status = event.status;
    _reconnectAttempt = event.attempt;
    _nextRetryIn = event.retryIn;

    if (event.status == ConnectionStatus.connected) {
      // 连上就开始计时：如果 3 秒内一帧遥测都没来（连上但没数据），同样算信号丢失
      _watchdog?.cancel();
      _watchdog = Timer(AppConfig.telemetryTimeout, _markSignalLost);
    } else {
      // 断线时清掉信号丢失标记，避免和「连接异常」两条提示同时出现
      _signalLost = false;
      _watchdog?.cancel();
      _watchdog = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _teardown();
    _mockTelemetry?.dispose();
    _mockTelemetry = null;
    _mockCommand?.dispose();
    _mockCommand = null;
    super.dispose();
  }
}
