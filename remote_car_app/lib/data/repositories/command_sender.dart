import '../models/vehicle_command.dart';

/// 指令发送抽象（上行通道唯一出口）。
///
/// 现在由 [MockCommandSender] 模拟网络延迟并打印日志；
/// 接真机时换成 `WebSocketCommandSender`，把 `send()` 里改成
/// `channel.sink.add(command.toJsonString())` 即可。
abstract class CommandSender {
  /// 发送一条指令。实现内部要负责序列化（[VehicleCommand.toJsonString]）。
  /// 抛异常 = 发送失败，调用方（Provider）会捕获并提示用户。
  Future<void> send(VehicleCommand command);

  /// 释放底层连接
  void dispose();
}
