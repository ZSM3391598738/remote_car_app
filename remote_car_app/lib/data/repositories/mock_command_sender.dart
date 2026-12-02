import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/vehicle_command.dart';
import 'command_sender.dart';

/// Mock 指令发送器：模拟一次网络往返（60~140ms），然后把指令 JSON 打印到控制台。
///
/// 接真机时只需要替换这个类，业务层完全不用改。
class MockCommandSender implements CommandSender {
  MockCommandSender();

  final Random _random = Random();
  bool _disposed = false;

  @override
  Future<void> send(VehicleCommand command) async {
    if (_disposed) {
      throw StateError('CommandSender 已释放');
    }

    // 模拟串口 + WiFi 的往返延迟，让「已发送」提示有个真实的手感
    final int latency = 60 + _random.nextInt(80);
    await Future<void>.delayed(Duration(milliseconds: latency));

    // flutter run 的控制台里能看到这一行，就是之后要交给 WebSocket 的原始报文
    debugPrint('[TX][Mock] ${command.toJsonString()}');
    debugPrint(
      '[TX][Mock] seq=${command.seq} '
      'dir=${command.payload.dir} '
      'speed=${command.payload.speed} '
      'latency=${latency}ms',
    );
  }

  @override
  void dispose() {
    _disposed = true;
  }
}
