import 'package:flutter/foundation.dart';

import '../models/vehicle_command.dart';
import '../services/ws_service.dart';
import 'command_sender.dart';

/// 真实 WebSocket 指令发送实现。
///
/// 职责：把 [VehicleCommand] 序列化成协议 JSON，交给 [WsService] 写进 socket。
/// 连接不可用时抛异常，由 [ControlProvider] 捕获后提示用户。
class WsCommandSender implements CommandSender {
  WsCommandSender({required WsService wire}) : _wire = wire;

  final WsService _wire;

  @override
  Future<void> send(VehicleCommand command) async {
    final String text = command.toJsonString();
    _wire.sendRaw(text); // 未连接会抛 StateError
    debugPrint('[TX][WS] $text');
  }

  @override
  void dispose() {
    // WsService 生命周期由 ConnectionManager 管理，这里无需释放
  }
}
