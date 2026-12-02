/// 遥测数据模型（下行：硬件 → App）
///
/// 协议（字段名不可改）：
/// {"type":"telemetry","ts":int,
///  "payload":{"lat":double,"lng":double,"speed":double,"heading":double,"battery":int,"rssi":int}}
class Telemetry {
  const Telemetry({
    required this.ts,
    required this.lat,
    required this.lng,
    required this.speed,
    required this.heading,
    required this.battery,
    required this.rssi,
  });

  /// 硬件侧时间戳（毫秒）
  final int ts;

  /// 纬度
  final double lat;

  /// 经度
  final double lng;

  /// 当前车速（m/s，由硬件上报，和 App 里设定的速度滑块不是同一个概念）
  final double speed;

  /// 车头朝向（0~360 度，正北为 0）
  final double heading;

  /// 电量百分比（0~100）
  final int battery;

  /// 信号强度（dBm，通常 -40 ~ -90）
  final int rssi;

  /// 从 JSON 解析。字段缺失或类型不对时给安全默认值，避免一条脏数据把 UI 打崩。
  factory Telemetry.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> payload =
        (json['payload'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
    return Telemetry(
      ts: _asInt(json['ts']),
      lat: _asDouble(payload['lat']),
      lng: _asDouble(payload['lng']),
      speed: _asDouble(payload['speed']),
      heading: _asDouble(payload['heading']),
      battery: _asInt(payload['battery']),
      rssi: _asInt(payload['rssi']),
    );
  }

  /// 序列化成协议格式（Mock 端与真机端都用这一份，保证上下行字段一致）
  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': 'telemetry',
        'ts': ts,
        'payload': <String, dynamic>{
          'lat': lat,
          'lng': lng,
          'speed': speed,
          'heading': heading,
          'battery': battery,
          'rssi': rssi,
        },
      };

  /// 空数据占位对象，UI 侧不用到处判空
  static const Telemetry empty = Telemetry(
    ts: 0,
    lat: 0,
    lng: 0,
    speed: 0,
    heading: 0,
    battery: 0,
    rssi: -100,
  );

  /// 是否已经收到过真实数据（ts 为 0 表示还没有）
  bool get hasData => ts > 0;

  static int _asInt(Object? value) => value is num ? value.toInt() : 0;

  static double _asDouble(Object? value) => value is num ? value.toDouble() : 0.0;

  @override
  String toString() =>
      'Telemetry(ts: $ts, lat: $lat, lng: $lng, speed: $speed, heading: $heading, battery: $battery, rssi: $rssi)';
}
