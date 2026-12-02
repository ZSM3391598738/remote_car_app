import 'dart:math' as math;

/// 坐标系转换工具（纯 Dart，不依赖 Flutter / 地图 SDK，方便单独跑单元测试）。
///
/// 为什么必须转：ESP32 的 GPS 输出的是 **WGS84** 原始经纬度，而高德/腾讯地图
/// 使用的是 **GCJ02（火星坐标）**。直接把 WGS84 丢给高德，位置会偏移
/// 300~600 米（北京约 555m，上海约 481m），地图上的车会跑到隔壁街区。
///
/// 三种坐标系速记：
/// - WGS84：GPS 国际标准（本项目遥测数据用的就是这个）
/// - GCJ02：国测局加密坐标，高德 / 腾讯 / 谷歌中国 使用
/// - BD09：百度在 GCJ02 上再加密一层，只有百度地图用
///
/// 算法来源：国测局公开的 GCJ02 正向偏移算法，各家实现基本一致。
/// 注意它只是「偏移量近似」，官方并未公开精确可逆解，因此反解用迭代逼近。
class CoordTransform {
  CoordTransform._();

  /// 克拉索夫斯基椭球长半轴
  static const double _a = 6378245.0;

  /// 椭球偏心率平方
  static const double _ee = 0.00669342162296594323;

  static const double _pi = 3.1415926535897932384626;

  /// 地球平均半径（米），用于 [distanceMeters]
  static const double _earthRadius = 6371008.8;

  /// 中国大陆粗略包围盒判断。落在境外就不做偏移（境外本来就没有 GCJ02 加密）。
  static bool outOfChina(double lat, double lng) {
    if (lng < 72.004 || lng > 137.8347) return true;
    if (lat < 0.8293 || lat > 55.8271) return true;
    return false;
  }

  /// WGS84 → GCJ02。
  ///
  /// 入参与返回都是 `(lat, lng)` 度。境外坐标原样返回。
  static ({double lat, double lng}) wgs84ToGcj02(double lat, double lng) {
    if (outOfChina(lat, lng)) {
      return (lat: lat, lng: lng);
    }

    // 1) 先算「粗偏移量」（以 105E / 35N 为原点的多项式 + 三角函数拟合）
    final double dLatRaw = _transformLat(lng - 105.0, lat - 35.0);
    final double dLngRaw = _transformLng(lng - 105.0, lat - 35.0);

    // 2) 再按椭球曲率把「米级偏移」换算成「度」
    final double radLat = lat / 180.0 * _pi;
    double magic = math.sin(radLat);
    magic = 1 - _ee * magic * magic;
    final double sqrtMagic = math.sqrt(magic);

    final double dLat = (dLatRaw * 180.0) /
        ((_a * (1 - _ee)) / (magic * sqrtMagic) * _pi);
    final double dLng =
        (dLngRaw * 180.0) / (_a / sqrtMagic * math.cos(radLat) * _pi);

    return (lat: lat + dLat, lng: lng + dLng);
  }

  /// GCJ02 → WGS84（迭代逼近）。
  ///
  /// 正向算法不可精确求逆，这里用「反向补偿 + 反复迭代」把误差压到厘米级。
  /// 5 次迭代后残差通常 < 1e-8 度（约 1 毫米），对遥控车定位完全够用。
  static ({double lat, double lng}) gcj02ToWgs84(double lat, double lng) {
    if (outOfChina(lat, lng)) {
      return (lat: lat, lng: lng);
    }
    double wgsLat = lat;
    double wgsLng = lng;
    for (int i = 0; i < 5; i++) {
      final ({double lat, double lng}) forward = wgs84ToGcj02(wgsLat, wgsLng);
      wgsLat += lat - forward.lat;
      wgsLng += lng - forward.lng;
    }
    return (lat: wgsLat, lng: wgsLng);
  }

  /// 两点间球面距离（米，Haversine）。
  ///
  /// 用途：判断「相机是不是被用户拖离车辆」，以及轨迹去抖。
  static double distanceMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    final double radLat1 = lat1 * _pi / 180.0;
    final double radLat2 = lat2 * _pi / 180.0;
    final double dLat = radLat2 - radLat1;
    final double dLng = (lng2 - lng1) * _pi / 180.0;

    final double sinDLat = math.sin(dLat / 2);
    final double sinDLng = math.sin(dLng / 2);
    final double h = sinDLat * sinDLat +
        math.cos(radLat1) * math.cos(radLat2) * sinDLng * sinDLng;
    final double clamped = h > 1.0 ? 1.0 : h;
    return 2 * _earthRadius * math.asin(math.sqrt(clamped));
  }

  // ---------------- 内部：两个偏移分量 ----------------

  static double _transformLat(double x, double y) {
    double ret = -100.0 +
        2.0 * x +
        3.0 * y +
        0.2 * y * y +
        0.1 * x * y +
        0.2 * math.sqrt(x.abs());
    ret += (20.0 * math.sin(6.0 * x * _pi) + 20.0 * math.sin(2.0 * x * _pi)) *
        2.0 /
        3.0;
    ret += (20.0 * math.sin(y * _pi) + 40.0 * math.sin(y / 3.0 * _pi)) *
        2.0 /
        3.0;
    ret += (160.0 * math.sin(y / 12.0 * _pi) + 320 * math.sin(y * _pi / 30.0)) *
        2.0 /
        3.0;
    return ret;
  }

  static double _transformLng(double x, double y) {
    double ret = 300.0 +
        x +
        2.0 * y +
        0.1 * x * x +
        0.1 * x * y +
        0.1 * math.sqrt(x.abs());
    ret += (20.0 * math.sin(6.0 * x * _pi) + 20.0 * math.sin(2.0 * x * _pi)) *
        2.0 /
        3.0;
    ret += (20.0 * math.sin(x * _pi) + 40.0 * math.sin(x / 3.0 * _pi)) *
        2.0 /
        3.0;
    ret += (150.0 * math.sin(x / 12.0 * _pi) + 300.0 * math.sin(x / 30.0 * _pi)) *
        2.0 /
        3.0;
    return ret;
  }
}
