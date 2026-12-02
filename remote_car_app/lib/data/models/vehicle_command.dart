import 'dart:convert';

/// 方向指令枚举。
///
/// [wire] 是协议里 `payload.dir` 的取值，必须和 ESP32 固件严格一致，不要改字符串；
/// [label] 只用于 UI 显示。
enum DriveDirection {
  forward('forward', '前进'),
  backward('backward', '后退'),
  left('left', '左转'),
  right('right', '右转'),
  stop('stop', '停止');

  const DriveDirection(this.wire, this.label);

  final String wire;
  final String label;
}

/// 指令 payload：{"action":"move","dir":"forward","speed":40}
class CommandPayload {
  const CommandPayload({
    required this.action,
    required this.dir,
    required this.speed,
  });

  /// 固定为 'move'（协议预留了其他 action 的扩展空间）
  final String action;

  /// forward / backward / left / right / stop
  final String dir;

  /// 期望速度 0~100（协议是 int）
  final int speed;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'action': action,
        'dir': dir,
        'speed': speed,
      };
}

/// 上行指令模型（App → 硬件）
///
/// 协议（字段名不可改）：
/// {"type":"cmd","seq":int,"ts":int,"payload":{"action":"move","dir":"...","speed":int}}
class VehicleCommand {
  const VehicleCommand({
    required this.seq,
    required this.ts,
    required this.payload,
    this.type = 'cmd',
  });

  /// 固定为 'cmd'
  final String type;

  /// 自增序号，从 1 开始。硬件侧可用它去重 / 判断丢包
  final int seq;

  /// 发送时刻（毫秒时间戳）
  final int ts;

  final CommandPayload payload;

  /// 构造一条移动指令（业务层唯一入口，避免到处手写 Map）
  factory VehicleCommand.move({
    required int seq,
    required int ts,
    required DriveDirection direction,
    required int speed,
  }) {
    return VehicleCommand(
      seq: seq,
      ts: ts,
      payload: CommandPayload(
        action: 'move',
        dir: direction.wire,
        speed: speed.clamp(0, 100).toInt(),
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'seq': seq,
        'ts': ts,
        'payload': payload.toJson(),
      };

  /// 真实发送时用这个字符串写 WebSocket
  String toJsonString() => jsonEncode(toJson());

  @override
  String toString() =>
      'VehicleCommand(seq: $seq, dir: ${payload.dir}, speed: ${payload.speed})';
}
