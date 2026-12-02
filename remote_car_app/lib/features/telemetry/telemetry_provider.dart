import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/models/telemetry.dart';
import '../../data/repositories/telemetry_repository.dart';
import '../../data/services/connection_manager.dart';

/// 遥测状态管理：订阅「当前活跃」的 [TelemetryRepository]，把最新一帧暴露给 UI。
///
/// 与数据源解耦的关键：它监听 [ConnectionManager]，模式切换（模拟 ⇄ 真实）时
/// 自动重新绑定到新的 Repository，UI 完全无感。
class TelemetryProvider extends ChangeNotifier {
  TelemetryProvider({required ConnectionManager connection})
      : _connection = connection {
    _connection.addListener(_onConnectionChanged);
    _bind();
  }

  final ConnectionManager _connection;

  TelemetryRepository? _repository;
  StreamSubscription<Telemetry>? _subscription;

  Telemetry _latest = Telemetry.empty;
  int _sampleCount = 0;
  String? _error;
  DateTime? _lastReceivedAt;
  bool _disposed = false;

  /// 数据源代数：每次换源（模拟 ⇄ 真实）自增。
  /// 轨迹、地图等"历史数据"持有者靠它判断要不要清空，避免把两套坐标混在一条线上。
  int _sourceGeneration = 0;

  int get sourceGeneration => _sourceGeneration;

  /// 最新一帧遥测（无数据时是 [Telemetry.empty]）
  Telemetry get latest => _latest;

  /// 累计收到帧数
  int get sampleCount => _sampleCount;

  /// 解析异常信息（不影响后续帧）
  String? get error => _error;

  DateTime? get lastReceivedAt => _lastReceivedAt;

  bool get hasData => _latest.hasData;

  void _onConnectionChanged() {
    _bind();
    if (_disposed) return;
    // 模式/连接状态变化时也让 UI 刷新（例如首帧占位文案、信号丢失提示）
    notifyListeners();
  }

  /// 绑定到 ConnectionManager 当前给出的 Repository（换源时重新订阅）
  void _bind() {
    final TelemetryRepository repo = _connection.telemetryRepository;
    if (identical(repo, _repository)) return;

    _subscription?.cancel();
    _repository = repo;
    _sourceGeneration++;

    // 换源后清空旧数据，避免真实模式里残留模拟坐标
    _latest = Telemetry.empty;
    _sampleCount = 0;
    _error = null;
    _lastReceivedAt = null;

    _subscription = repo.telemetryStream.listen(
      _handleTelemetry,
      onError: _handleError,
    );
    unawaited(repo.start());
  }

  void _handleTelemetry(Telemetry telemetry) {
    if (_disposed) return;
    _latest = telemetry;
    _sampleCount++;
    _lastReceivedAt = DateTime.now();
    _error = null;
    notifyListeners();
  }

  void _handleError(Object error, StackTrace stackTrace) {
    if (_disposed) return;
    _error = error.toString();
    debugPrint('[TelemetryProvider] 数据流异常: $error');
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connection.removeListener(_onConnectionChanged);
    _subscription?.cancel();
    _subscription = null;
    // Repository 由 ConnectionManager 统一持有与释放，这里不要 dispose
    super.dispose();
  }
}
