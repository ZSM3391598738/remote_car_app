import 'dart:async';
import 'dart:math' as math;

import 'package:amap_flutter_base/amap_flutter_base.dart';
import 'package:amap_flutter_map/amap_flutter_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/config/amap_config.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/coord_transform.dart';
import '../../../data/models/telemetry.dart';
import '../models/track_point.dart';
import 'map_info_overlay.dart';
import 'vehicle_marker_icon.dart';

/// 高德地图承载组件（地图页唯一接触地图 SDK 的地方）。
///
/// 它负责四件事：
/// 1. **Marker 平滑移动**：遥测 500ms 一帧，直接改坐标会「跳格」，
///    这里在上一帧与本帧之间做 600ms 缓动插值（约 25fps 刷新），看起来是连续行驶。
/// 2. **Marker 旋转**：`Marker.rotation = heading`（顺时针度数，图标默认朝北）。
/// 3. **相机跟随 / 暂停跟随**：用户拖动地图 → 回调 `onFollowPaused`；
///    点「回到车辆」→ 回调 `onRecenter` 并自己把相机拉回去。
/// 4. **轨迹折线**：把 GCJ02 轨迹点画成一条 Polyline（复用同一个 id，避免每帧重建）。
///
/// 关于「怎么区分用户拖动和程序自己移动相机」这个经典坑：
/// 插件只有 `onCameraMove` / `onCameraMoveEnd`，没有"移动来源"参数。
/// 所以用两重判据：① 主动 moveCamera 后 900ms 内的回调一律忽略；
/// ② 相机中心离车辆超过 25m 才认定是真的被拖走了。缩放不清除跟随（缩放不改变中心）。
class VehicleMap extends StatefulWidget {
  const VehicleMap({
    super.key,
    required this.telemetry,
    required this.target,
    required this.track,
    required this.trackLabel,
    required this.following,
    required this.onFollowPaused,
    required this.onRecenter,
  });

  /// 原始遥测（浮层显示速度/朝向/电量用，注意这里还是 WGS84 数值）
  final Telemetry telemetry;

  /// 车辆位置（**已转成 GCJ02**），null 表示还没收到数据
  final LatLng? target;

  /// 轨迹点（GCJ02）
  final List<TrackPoint> track;

  /// 轨迹摘要文案
  final String trackLabel;

  /// 是否正在跟随车辆
  final bool following;

  /// 用户拖动地图 → 请求暂停跟随
  final VoidCallback onFollowPaused;

  /// 点「回到车辆」→ 请求恢复跟随
  final VoidCallback onRecenter;

  @override
  State<VehicleMap> createState() => _VehicleMapState();
}

class _VehicleMapState extends State<VehicleMap>
    with SingleTickerProviderStateMixin {
  /// 插值时长：略大于遥测间隔（500ms），两帧之间不会出现"停一下再动"
  static const int _lerpMs = 600;

  /// 最小重绘间隔（毫秒），25fps。每帧都会走一次 platform channel，别刷太狠
  static const int _minFrameMs = 40;

  /// 用 Stopwatch 而不是 Ticker 的 elapsed：Ticker 停掉后 elapsed 会重置
  final Stopwatch _clock = Stopwatch()..start();

  AMapController? _controller;
  Ticker? _ticker;
  BitmapDescriptor? _icon;
  String? _approvalNumber;

  // Marker / Polyline 缓存：靠 copyWith 保住 id，原生侧才能"移动"而不是"删了重加"
  Marker? _marker;
  Polyline? _polyline;

  // 插值状态
  LatLng? _displayed;
  LatLng? _from;
  LatLng? _to;
  double _heading = 0;
  double _headingFrom = 0;
  double _headingTo = 0;
  int _animStartMs = 0;
  int _lastPaintMs = 0;

  /// 程序化移动相机的时间窗，窗内的相机回调不计入"用户拖动"
  DateTime _suppressCameraUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// 最近一次相机回调的中心点，用来判断下一次跟随是不是"跨了几百米的大跳"
  LatLng? _cameraCenter;

  LatLng? get _target {
    final LatLng? t = widget.target;
    return t;
  }

  /// 首帧之前先用 Mock 起点垫着，避免地图开在 SDK 默认的北京天安门
  late final LatLng _initialTarget = _target ?? _fallbackCenter();

  static LatLng _fallbackCenter() {
    final ({double lat, double lng}) gcj = CoordTransform.wgs84ToGcj02(
      AppConfig.mockOriginLat,
      AppConfig.mockOriginLng,
    );
    return LatLng(gcj.lat, gcj.lng);
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _displayed = _target;
    _heading = widget.telemetry.heading;
    _headingTo = _heading;
    unawaited(_loadIcon());
  }

  @override
  void didUpdateWidget(covariant VehicleMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    final LatLng? target = _target;
    if (target == null) return;

    final bool moved = _to == null ||
        _to!.latitude != target.latitude ||
        _to!.longitude != target.longitude;
    final bool turned = widget.telemetry.heading != oldWidget.telemetry.heading;

    if (moved || turned) {
      _animateTo(target, widget.telemetry.heading);
    }

    // 刚恢复跟随 / 车在动，都要把相机拉回车上
    final bool followJustEnabled = widget.following && !oldWidget.following;
    if (widget.following && (moved || followJustEnabled)) {
      _followCamera(target);
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _ticker = null;
    super.dispose();
  }

  // ---------------- 数据 → 画面 ----------------

  Future<void> _loadIcon() async {
    final BitmapDescriptor icon = await VehicleMarkerIcon.load();
    if (!mounted) return;
    setState(() => _icon = icon);
  }

  Future<void> _loadApprovalNumber(AMapController controller) async {
    try {
      final String? number = await controller.getMapContentApprovalNumber();
      if (!mounted || number == null || number.isEmpty) return;
      setState(() => _approvalNumber = number);
    } catch (_) {
      // 审图号拿不到不影响地图功能，静默忽略
    }
  }

  void _animateTo(LatLng target, double heading) {
    final LatLng from = _displayed ?? target;
    final double headingFrom = _heading;

    _from = from;
    _to = target;
    _headingFrom = headingFrom;
    _headingTo = heading;
    _animStartMs = _clock.elapsedMilliseconds;
    _lastPaintMs = 0;

    final bool sameSpot =
        from.latitude == target.latitude && from.longitude == target.longitude;
    final bool sameHeading = (headingFrom - heading).abs() < 0.05;
    if (sameSpot && sameHeading) {
      _displayed = target;
      _heading = heading;
      return;
    }
    _resumeTicker();
  }

  void _resumeTicker() {
    final Ticker? ticker = _ticker;
    if (ticker == null || ticker.isActive) return;
    ticker.start();
  }

  void _onTick(Duration _) {
    if (!mounted) return;
    final LatLng? from = _from;
    final LatLng? to = _to;
    if (from == null || to == null) {
      _ticker?.stop();
      return;
    }

    final int now = _clock.elapsedMilliseconds;
    double progress = (now - _animStartMs) / _lerpMs;
    if (progress < 0) progress = 0;
    if (progress > 1) progress = 1;

    // 节流：非最后一帧时，间隔不足 _minFrameMs 就跳过（省 platform channel）
    if (progress < 1 && now - _lastPaintMs < _minFrameMs) return;
    _lastPaintMs = now;

    // easeOutCubic：起步快、收尾稳，比线性更像真车
    final double eased = 1 - math.pow(1 - progress, 3).toDouble();

    final LatLng position = LatLng(
      from.latitude + (to.latitude - from.latitude) * eased,
      from.longitude + (to.longitude - from.longitude) * eased,
    );
    final double heading = _lerpAngle(_headingFrom, _headingTo, eased);

    setState(() {
      _displayed = position;
      _heading = heading;
    });

    if (progress >= 1) {
      _ticker?.stop();
      _displayed = to;
      _heading = _headingTo;
    }
  }

  /// 角度插值：359° → 1° 走 2°，而不是倒着转 358°
  static double _lerpAngle(double from, double to, double t) {
    double delta = (to - from) % 360;
    if (delta < 0) delta += 360;
    if (delta > 180) delta -= 360;
    double value = (from + delta * t) % 360;
    if (value < 0) value += 360;
    return value;
  }

  // ---------------- 相机 ----------------

  void _markProgrammaticCamera() {
    _suppressCameraUntil = DateTime.now().add(AmapConfig.cameraSuppress);
  }

  void _followCamera(LatLng target) {
    final AMapController? controller = _controller;
    if (controller == null) return;

    // 只在"大跨度跳转"（首次定位、切模式换了场地）时开抑制窗。
    // 正常跟随时相机一直贴着车，中心离车不会超过一帧位移（几十米内），
    // 依赖下面的距离判据就够——这样用户随时拖地图都能被识别出来。
    final LatLng? center = _cameraCenter;
    final bool bigJump = center == null ||
        CoordTransform.distanceMeters(
              center.latitude,
              center.longitude,
              target.latitude,
              target.longitude,
            ) >
            80;
    if (bigJump) _markProgrammaticCamera();

    unawaited(
      controller.moveCamera(
        CameraUpdate.newLatLng(target),
        animated: true,
        duration: AmapConfig.cameraAnim.inMilliseconds,
      ),
    );
  }

  void _handleCameraMove(CameraPosition position) {
    // 先记住相机中心：即使本次回调被抑制，也能让下一次"大跳"判断更准
    _cameraCenter = position.target;

    if (!widget.following) return;
    if (DateTime.now().isBefore(_suppressCameraUntil)) return;

    final LatLng? target = _target;
    if (target == null) return;

    final double drift = CoordTransform.distanceMeters(
      position.target.latitude,
      position.target.longitude,
      target.latitude,
      target.longitude,
    );
    if (drift > AmapConfig.userDragThresholdMeters) {
      widget.onFollowPaused();
    }
  }

  void _handleMapCreated(AMapController controller) {
    _controller = controller;
    _markProgrammaticCamera();
    unawaited(
      controller.moveCamera(
        CameraUpdate.newLatLngZoom(
          _target ?? _initialTarget,
          AmapConfig.vehicleZoom,
        ),
        animated: false,
      ),
    );
    unawaited(_loadApprovalNumber(controller));
  }

  void _recenter() {
    widget.onRecenter();
    final LatLng? target = _target;
    final AMapController? controller = _controller;
    if (target == null || controller == null) return;
    _markProgrammaticCamera();
    unawaited(
      controller.moveCamera(
        CameraUpdate.newLatLngZoom(target, AmapConfig.vehicleZoom),
        animated: true,
        duration: AmapConfig.cameraAnim.inMilliseconds,
      ),
    );
  }

  // ---------------- 覆盖物 ----------------

  Marker _ensureMarker(LatLng position) {
    final BitmapDescriptor icon = _icon ?? BitmapDescriptor.defaultMarker;
    final Marker? previous = _marker;
    final Marker next;
    if (previous == null) {
      next = Marker(
        position: position,
        rotation: _heading,
        icon: icon,
        // 锚点放中心：箭头绕自身中心旋转才对称（默认 (0.5,1.0) 是"针尖"锚点）
        anchor: const Offset(0.5, 0.5),
        zIndex: 10,
        infoWindowEnable: false,
      );
    } else {
      next = previous.copyWith(
        positionParam: position,
        rotationParam: _heading,
        iconParam: icon,
      );
    }
    _marker = next;
    return next;
  }

  Polyline? _ensurePolyline() {
    final List<TrackPoint> track = widget.track;
    if (track.length < 2) {
      _polyline = null;
      return null;
    }

    final List<LatLng> points = <LatLng>[];
    for (final TrackPoint point in track) {
      points.add(LatLng(point.lat, point.lng));
    }

    final Polyline? previous = _polyline;
    final Polyline next = previous == null
        ? Polyline(
            points: points,
            width: AmapConfig.trackWidth,
            color: const Color(AmapConfig.trackColor),
            joinType: JoinType.round,
            capType: CapType.round,
          )
        : previous.copyWith(pointsParam: points);
    _polyline = next;
    return next;
  }

  // ---------------- 构建 ----------------

  @override
  Widget build(BuildContext context) {
    final LatLng? target = _target;
    final LatLng? markerAt = _displayed ?? target;
    final Marker? marker = markerAt == null ? null : _ensureMarker(markerAt);
    final Polyline? polyline = _ensurePolyline();

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            child: AMapWidget(
              apiKey: AmapConfig.apiKey,
              privacyStatement: AmapConfig.privacy,
              initialCameraPosition: CameraPosition(
                target: _initialTarget,
                zoom: AmapConfig.initialZoom,
              ),
              mapType: MapType.normal,
              // 关掉倾斜/旋转手势：遥控场景下歪着的图会让人分不清方向，
              // 而且相机旋转会让"跟随判断"变复杂
              tiltGesturesEnabled: false,
              rotateGesturesEnabled: false,
              scaleEnabled: false,
              compassEnabled: false,
              labelsEnabled: true,
              buildingsEnabled: true,
              trafficEnabled: false,
              touchPoiEnabled: false,
              onMapCreated: _handleMapCreated,
              onCameraMove: _handleCameraMove,
              onCameraMoveEnd: _handleCameraMove,
              markers: marker == null ? const <Marker>{} : <Marker>{marker},
              polylines:
                  polyline == null ? const <Polyline>{} : <Polyline>{polyline},
            ),
          ),

          // 顶部实时信息浮层
          Positioned(
            left: 10,
            right: 10,
            top: 10,
            child: MapInfoOverlay(
              telemetry: widget.telemetry,
              approvalNumber: _approvalNumber,
              trackLabel: widget.track.isEmpty
                  ? null
                  : '${widget.trackLabel} · ${widget.track.length} 点',
            ),
          ),

          // 用户拖走地图后出现的「回到车辆」按钮
          if (!widget.following)
            Positioned(
              right: 12,
              bottom: 12,
              child: _RecenterButton(onTap: _recenter),
            ),

          // 还没有遥测时的等待提示
          if (target == null)
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xE00E1116),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: AppTheme.accent,
                      ),
                    ),
                    SizedBox(width: 8),
                    Text(
                      '等待遥测数据…',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 「回到车辆」胶囊按钮
class _RecenterButton extends StatelessWidget {
  const _RecenterButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.accent,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x55000000),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.my_location, size: 16, color: Color(0xFF06231C)),
              SizedBox(width: 6),
              Text(
                '回到车辆',
                style: TextStyle(
                  color: Color(0xFF06231C),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
