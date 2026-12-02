import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/config/app_config.dart';
import '../models/telemetry.dart';
import 'telemetry_repository.dart';

/// Mock 遥测数据源：每 500ms 生成一帧，通过 Stream 推给 UI。
///
/// 模拟规则（够真实、又不至于让 UI 乱跳）：
/// - 坐标：在原地点附近随机漂移，超过约 ±130m 就被拉回，不会越飘越远
/// - 朝向：±6°/帧 的随机游走，0~360 循环
/// - 车速：±0.35 m/s 的平滑随机游走，限制在 0~3.5 m/s
/// - 电量：每 20 帧（10 秒）掉 1%，模拟缓慢放电
/// - 信号：-48 ~ -88 dBm 之间的随机游走
class MockTelemetryRepository implements TelemetryRepository {
  MockTelemetryRepository({
    this.interval = AppConfig.mockInterval,
    double originLat = AppConfig.mockOriginLat,
    double originLng = AppConfig.mockOriginLng,
  })  : _originLat = originLat,
        _originLng = originLng,
        _lat = originLat,
        _lng = originLng;

  /// 推送间隔（默认 500ms，测试时可在构造里缩短）
  final Duration interval;

  final double _originLat;
  final double _originLng;

  /// 漂移半径（度）。0.0012 度 ≈ 130m，够地图占位区看出动静
  static const double _maxDrift = 0.0012;

  final StreamController<Telemetry> _controller =
      StreamController<Telemetry>.broadcast();
  final Random _random = Random();

  Timer? _timer;
  bool _running = false;
  bool _disposed = false;

  // ---- 模拟状态 ----
  int _tickCount = 0;
  double _lat;
  double _lng;
  double _heading = 0;
  double _speed = 0;
  int _battery = 96;
  int _rssi = -62;

  @override
  Stream<Telemetry> get telemetryStream => _controller.stream;

  @override
  Future<void> start() async {
    if (_disposed || _running) return;
    _running = true;
    _timer = Timer.periodic(interval, (_) => _emit());
    // 立刻推一帧，UI 不用等 500ms 才有数据
    _emit();
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _running = false;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _running = false;
    _controller.close();
  }

  /// 生成并推送一帧遥测
  void _emit() {
    if (_disposed || _controller.isClosed) return;
    _tickCount++;

    // 1) 坐标随机漂移 + 边界拉回
    _lat += (_random.nextDouble() - 0.5) * 0.00016;
    _lng += (_random.nextDouble() - 0.5) * 0.00016;
    final double dLat = _lat - _originLat;
    final double dLng = _lng - _originLng;
    if (dLat.abs() > _maxDrift) {
      _lat = _originLat + _maxDrift * dLat.sign;
    }
    if (dLng.abs() > _maxDrift) {
      _lng = _originLng + _maxDrift * dLng.sign;
    }

    // 2) 朝向平滑游走
    _heading = (_heading + (_random.nextDouble() - 0.5) * 12) % 360;
    if (_heading < 0) _heading += 360;

    // 3) 车速平滑游走（0 ~ 3.5 m/s）
    _speed = (_speed + (_random.nextDouble() - 0.5) * 0.7).clamp(0.0, 3.5).toDouble();

    // 4) 电量：每 20 帧（10s）掉 1%，最低到 0
    if (_tickCount % 20 == 0 && _battery > 0) {
      _battery -= 1;
    }

    // 5) 信号强度随机游走
    _rssi = (_rssi + _random.nextInt(5) - 2).clamp(-88, -48).toInt();

    final Telemetry telemetry = Telemetry(
      ts: DateTime.now().millisecondsSinceEpoch,
      lat: _lat,
      lng: _lng,
      speed: _speed,
      heading: _heading,
      battery: _battery,
      rssi: _rssi,
    );

    // Mock 阶段把帧数据打到控制台，方便和后面的真实 WebSocket 日志对照
    if (kDebugMode && _tickCount % 10 == 1) {
      debugPrint('[RX][Mock] ${telemetry.toJson()}');
    }

    _controller.add(telemetry);
  }
}
