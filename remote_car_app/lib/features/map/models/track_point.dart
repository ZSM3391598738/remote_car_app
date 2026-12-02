/// 轨迹点（**已经是 GCJ02**，可以直接交给高德绘制）。
///
/// 特意不叫 LatLng，避免和地图 SDK 的类型混用：
/// 这个类型只表示「纠偏后可直接上图」的点，WGS84 原始值请留在 Telemetry 里。
class TrackPoint {
  const TrackPoint({
    required this.lat,
    required this.lng,
    required this.at,
  });

  /// 纬度（GCJ02）
  final double lat;

  /// 经度（GCJ02）
  final double lng;

  /// 收到该点的时间（本机时钟，用于「最近 5 分钟」滑窗裁剪）
  final DateTime at;

  @override
  String toString() =>
      'TrackPoint(${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)})';
}
