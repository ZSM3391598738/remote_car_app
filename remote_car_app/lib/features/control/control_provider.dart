import 'package:flutter/foundation.dart';

import '../../data/models/connection_state.dart';
import '../../data/models/vehicle_command.dart';
import '../../data/services/connection_manager.dart';

/// 控制页状态：速度设定、seq 自增、发送中状态、最近一次发送结果。
///
/// 连接相关的判断（能不能发、为什么不能发）全部从 [ConnectionManager] 推导，
/// 不在这里另存一份状态，避免出现「按钮可用但连不上」的不一致。
class ControlProvider extends ChangeNotifier {
  ControlProvider({required ConnectionManager connection})
      : _connection = connection {
    _connection.addListener(_onConnectionChanged);
  }

  final ConnectionManager _connection;

  // ---------------- 速度滑块（指令速度 0~100） ----------------
  double _speed = 40;

  double get speed => _speed;

  void setSpeed(double value) {
    final double next = value.clamp(0, 100).toDouble();
    if (next == _speed) return;
    _speed = next;
    notifyListeners();
  }

  // ---------------- 发送能力 ----------------

  bool _sending = false;

  bool get sending => _sending;

  /// 是否允许发送：必须已连接，且没有正在发送的指令
  bool get canSend => _connection.canSend && !_sending;

  /// 按钮不可用时的原因文案（给 UI 直接显示）
  String get blockReason {
    if (_sending) return '正在发送…';
    return switch (_connection.status) {
      ConnectionStatus.connected =>
        _connection.isMock ? '模拟模式：指令只打印到控制台' : '',
      ConnectionStatus.connecting => '正在连接，指令暂不可用',
      ConnectionStatus.error => '连接异常，正在重连，指令暂不可用',
      ConnectionStatus.disconnected => '未连接，指令暂不可用',
    };
  }

  // ---------------- 指令发送 ----------------
  int _seq = 0;

  /// 已成功发送的指令条数（同时是最后一次使用的 seq）
  int get seq => _seq;

  String? _lastResult;
  int? _lastSeq;
  DriveDirection? _lastDirection;
  int? _lastSentSpeed;
  DateTime? _lastSentAt;

  String? get lastResult => _lastResult;

  int? get lastSeq => _lastSeq;

  DriveDirection? get lastDirection => _lastDirection;

  int? get lastSentSpeed => _lastSentSpeed;

  DateTime? get lastSentAt => _lastSentAt;

  /// 发送一条方向指令。
  ///
  /// 流程：连接闸门 → 拼协议对象（seq 自增）→ 交给当前 CommandSender → 记录结果。
  /// 发送失败时 seq 不推进，保证硬件侧看到的序号连续、可判断丢包。
  Future<void> sendCommand(DriveDirection direction) async {
    if (_sending) return;

    if (!_connection.canSend) {
      _lastResult = '连接未就绪，指令未发送';
      notifyListeners();
      return;
    }

    _sending = true;
    _lastDirection = direction;
    notifyListeners();

    final int nextSeq = _seq + 1;
    final VehicleCommand command = VehicleCommand.move(
      seq: nextSeq,
      ts: DateTime.now().millisecondsSinceEpoch,
      direction: direction,
      speed: _speed.round(),
    );

    try {
      await _connection.commandSender.send(command);
      _seq = nextSeq;
      _lastSeq = nextSeq;
      _lastSentSpeed = command.payload.speed;
      _lastSentAt = DateTime.now();
      _lastResult = '已发送 seq=$nextSeq';
    } catch (error) {
      _lastResult = '发送失败：$error';
      debugPrint('[ControlProvider] 发送失败: $error');
    } finally {
      _sending = false;
      notifyListeners();
    }
  }

  void _onConnectionChanged() {
    // 连接状态变化会直接影响 canSend / blockReason，通知 UI 重建按钮
    notifyListeners();
  }

  @override
  void dispose() {
    _connection.removeListener(_onConnectionChanged);
    // CommandSender 由 ConnectionManager 持有与释放
    super.dispose();
  }
}
