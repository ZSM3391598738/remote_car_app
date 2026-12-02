import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/config/app_config.dart';
import '../models/telemetry.dart';
import '../repositories/telemetry_repository.dart';
import '../services/ws_service.dart';

/// 真实 WebSocket 遥测实现。
///
/// 职责：把 [WsService] 收到的原始文本帧，解析成 [Telemetry] 再推给上层。
/// 只处理 `type == "telemetry"` 的帧，其他类型（将来可能有心跳/应答）直接忽略。
class WsTelemetryRepository implements TelemetryRepository {
  WsTelemetryRepository({required WsService wire}) : _wire = wire;

  final WsService _wire;
  final StreamController<Telemetry> _controller =
      StreamController<Telemetry>.broadcast();

  StreamSubscription<String>? _sub;
  bool _disposed = false;

  @override
  Stream<Telemetry> get telemetryStream => _controller.stream;

  @override
  Future<void> start() async {
    if (_disposed) return;
    _sub ??= _wire.frames.listen(_onFrame);
    await _wire.connect();
  }

  @override
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    await _wire.disconnect();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _sub?.cancel();
    _sub = null;
    _controller.close();
    // 注意：[WsService] 由 ConnectionManager 统一持有与释放，这里不 dispose 它，
    // 否则同一连接上的 CommandSender 会被一起干掉。
  }

  void _onFrame(String text) {
    if (_disposed || _controller.isClosed) return;
    try {
      final dynamic decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['type'] != AppConfig.typeTelemetry) return;
      _controller.add(Telemetry.fromJson(decoded));
    } catch (error) {
      // 一条脏报文不能打断整条流
      debugPrint('[WS][TLM] 解析失败: $error <- $text');
    }
  }
}
