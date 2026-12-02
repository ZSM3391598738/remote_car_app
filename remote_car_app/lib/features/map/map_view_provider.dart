import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../core/utils/coord_transform.dart';
import '../../data/models/telemetry.dart';
import '../telemetry/telemetry_provider.dart';
import 'models/track_point.dart';

/// 地图视图状态：车辆位置（GCJ02）、最近 N 分钟轨迹、是否跟随。
///
/// 职责边界：
/// - 只管「数据 → 地图要画什么」，不碰任何 `AMapWidget` / 相机 API
/// - 遥测是 WGS84，进这里的第一件事就是 [CoordTransform.wgs84ToGcj02] 纠偏
/// - 相机跟随由 `VehicleMap` 执行，但「是否跟随」这个开关状态由本类持有
///   （用户一拖地图，地图只回调 `pauseFollowing()`，状态仍然只有一份）
class MapViewProvider extends ChangeNotifier {
  MapViewProvider({
    required TelemetryProvider telemetry,
    Duration window = const Duration(minutes: 5),
  })  : _telemetry = telemetry,
        _window = window,
        _generation = telemetry.sourceGeneration {
    _telemetry.addListener(_onTelemetryChanged);
    _seedFromTelemetry();
    // 断流时也要让旧轨迹自然"过期"，否则信号一丢，5 分钟窗口就冻在那里了
    _pruneTimer = Timer.periodic(const Duration(seconds: 10), (_) => _tickPrune());
  }

  final TelemetryProvider _telemetry;

  /// 轨迹保留时长，默认 5 分钟
  final Duration _window;

  /// 单条轨迹最多点数（500ms 一帧 × 5 分钟 = 600，留一倍余量足够）
  static const int _maxPoints = 1200;

  final List<TrackPoint> _track = <TrackPoint>[];

  TrackPoint? _vehicle;
  bool _following = true;
  int _lastTs = 0;
  int _generation;
  bool _disposed = false;
  Timer? _pruneTimer;

  // ---------------- 对外只读 ----------------

  /// 车辆当前位置（GCJ02），还没收到遥测时为 null
  TrackPoint? get vehicle => _vehicle;

  /// 轨迹点（GCJ02，按时间升序，只读视图，避免 UI 侧误改）
  List<TrackPoint> get track => UnmodifiableListView<TrackPoint>(_track);

  /// 轨迹点数量
  int get trackPointCount => _track.length;

  /// 够不够画一条线（至少 2 个点）
  bool get hasTrack => _track.length >= 2;

  /// 是否处于「跟随车辆」状态
  bool get following => _following;

  /// 轨迹窗口文案，如 "5 分钟"
  String get windowLabel => '${_window.inMinutes} 分钟';

  // ---------------- 跟随开关 ----------------

  /// 用户手动拖动地图 → 暂停跟随（由 VehicleMap 在判断出拖动后调用）
  void pauseFollowing() {
    if (_disposed || !_following) return;
    _following = false;
    notifyListeners();
  }

  /// 点「回到车辆」→ 恢复跟随
  void resumeFollowing() {
    if (_disposed || _following) return;
    _following = true;
    notifyListeners();
  }

  void toggleFollowing() {
    if (_following) {
      pauseFollowing();
    } else {
      resumeFollowing();
    }
  }

  /// 清空轨迹（换场地 / 重新开始记录时用）
  void clearTrack() {
    if (_disposed || _track.isEmpty) return;
    _track.clear();
    notifyListeners();
  }

  // ---------------- 内部 ----------------

  void _seedFromTelemetry() {
    final Telemetry latest = _telemetry.latest;
    if (!latest.hasData) return;
    _append(latest);
  }

  void _onTelemetryChanged() {
    if (_disposed) return;

    // 换数据源（模拟 ⇄ 真实）：坐标体系完全不同，旧轨迹必须丢弃
    final int generation = _telemetry.sourceGeneration;
    if (generation != _generation) {
      _generation = generation;
      _track.clear();
      _vehicle = null;
      _lastTs = 0;
      notifyListeners();
    }

    final Telemetry latest = _telemetry.latest;
    if (!latest.hasData) {
      // 数据源被清空（切模式瞬间），车辆位置也一起清掉，避免地图停在上一个场地
      if (_vehicle != null) {
        _vehicle = null;
        notifyListeners();
      }
      return;
    }

    // 同一帧会被上层多次通知（连接状态变化也会 notify），靠 ts 去重
    if (latest.ts == _lastTs) return;
    _append(latest);
  }

  void _append(Telemetry telemetry) {
    _lastTs = telemetry.ts;

    // ★ 关键一步：WGS84 → GCJ02。存进去的就是能直接上图的高德坐标
    final ({double lat, double lng}) gcj =
        CoordTransform.wgs84ToGcj02(telemetry.lat, telemetry.lng);

    final TrackPoint point = TrackPoint(
      lat: gcj.lat,
      lng: gcj.lng,
      at: DateTime.now(),
    );

    _vehicle = point;
    _track.add(point);
    _prune();
    notifyListeners();
  }

  /// 按时间滑窗裁剪 + 限量裁剪
  void _prune() {
    final DateTime cutoff = DateTime.now().subtract(_window);
    while (_track.isNotEmpty && _track.first.at.isBefore(cutoff)) {
      _track.removeAt(0);
    }
    while (_track.length > _maxPoints) {
      _track.removeAt(0);
    }
  }

  void _tickPrune() {
    if (_disposed || _track.isEmpty) return;
    final int before = _track.length;
    _prune();
    if (_track.length != before) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _telemetry.removeListener(_onTelemetryChanged);
    super.dispose();
  }
}
