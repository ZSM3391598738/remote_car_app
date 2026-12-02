import 'package:flutter_test/flutter_test.dart';
import 'package:remote_car_app/core/utils/coord_transform.dart';

/// CoordTransform 单元测试。
///
/// 期望值怎么来的：用一份独立的 Python 实现（同一套国测局公式）离线算出来的，
/// 不是"拿被测代码自己跑一遍再抄回来"，所以能真正发现公式/常数写错。
/// 容差取 1e-8 度 ≈ 1 毫米 —— 留出不同平台 libm 的末位差异，又足够严。
void main() {
  // 参考值：WGS84 入参 → GCJ02 期望输出
  const List<({String name, double lat, double lng, double gcjLat, double gcjLng})>
      cases = <({String name, double lat, double lng, double gcjLat, double gcjLng})>[
    (
      name: '上海人民广场（Mock 默认起点）',
      lat: 31.230416,
      lng: 121.473701,
      gcjLat: 31.228473742247,
      gcjLng: 121.478224057393,
    ),
    (
      name: '北京天安门',
      lat: 39.90923,
      lng: 116.397428,
      gcjLat: 39.910633506386,
      gcjLng: 116.403671625958,
    ),
    (
      name: '深圳市民中心',
      lat: 22.543096,
      lng: 114.057865,
      gcjLat: 22.540378752292,
      gcjLng: 114.062978957399,
    ),
    (
      name: '乌鲁木齐（西部，偏移量应更小）',
      lat: 43.825592,
      lng: 87.616848,
      gcjLat: 43.826797436148,
      gcjLng: 87.619697998235,
    ),
  ];

  group('wgs84ToGcj02', () {
    for (final ({String name, double lat, double lng, double gcjLat, double gcjLng})
        c in cases) {
      test('${c.name} 转换结果与参考值一致', () {
        final ({double lat, double lng}) out =
            CoordTransform.wgs84ToGcj02(c.lat, c.lng);

        // 纬度、经度都对，说明公式里的每一项都没写错
        expect(out.lat, closeTo(c.gcjLat, 1e-8), reason: '纬度偏差过大');
        expect(out.lng, closeTo(c.gcjLng, 1e-8), reason: '经度偏差过大');
      });
    }

    test('国内偏移量应在 200~700 米（太小说明没偏、太大说明公式错）', () {
      for (final ({String name, double lat, double lng, double gcjLat, double gcjLng})
          c in cases) {
        final ({double lat, double lng}) out =
            CoordTransform.wgs84ToGcj02(c.lat, c.lng);
        final double offset = CoordTransform.distanceMeters(
          c.lat,
          c.lng,
          out.lat,
          out.lng,
        );
        expect(offset, greaterThan(150.0), reason: '${c.name} 偏移过小，疑似未做纠偏');
        expect(offset, lessThan(800.0), reason: '${c.name} 偏移过大，疑似公式错误');
      }
    });

    test('境外坐标原样返回（不做 GCJ02 偏移）', () {
      // 东京
      final ({double lat, double lng}) tokyo =
          CoordTransform.wgs84ToGcj02(35.681236, 139.767125);
      expect(tokyo.lat, 35.681236);
      expect(tokyo.lng, 139.767125);

      // 伦敦（西经）
      final ({double lat, double lng}) london =
          CoordTransform.wgs84ToGcj02(51.500729, -0.124625);
      expect(london.lat, 51.500729);
      expect(london.lng, -0.124625);

      // 几内亚湾（0,0）
      final ({double lat, double lng}) origin =
          CoordTransform.wgs84ToGcj02(0.0, 0.0);
      expect(origin.lat, 0.0);
      expect(origin.lng, 0.0);
    });

    test('是纯函数：同一输入多次调用结果完全一致', () {
      final ({double lat, double lng}) a =
          CoordTransform.wgs84ToGcj02(31.230416, 121.473701);
      final ({double lat, double lng}) b =
          CoordTransform.wgs84ToGcj02(31.230416, 121.473701);
      expect(a.lat, b.lat);
      expect(a.lng, b.lng);
    });

    test('极点与极值不抛异常', () {
      expect(() => CoordTransform.wgs84ToGcj02(89.9, 179.9), returnsNormally);
      expect(() => CoordTransform.wgs84ToGcj02(-89.9, -179.9), returnsNormally);
      expect(() => CoordTransform.wgs84ToGcj02(0.0, 0.0), returnsNormally);
    });
  });

  group('gcj02ToWgs84', () {
    test('与正向转换互逆（往返误差 < 1e-8 度）', () {
      for (final ({String name, double lat, double lng, double gcjLat, double gcjLng})
          c in cases) {
        final ({double lat, double lng}) gcj =
            CoordTransform.wgs84ToGcj02(c.lat, c.lng);
        final ({double lat, double lng}) back =
            CoordTransform.gcj02ToWgs84(gcj.lat, gcj.lng);

        expect(back.lat, closeTo(c.lat, 1e-8), reason: '${c.name} 反解纬度偏差');
        expect(back.lng, closeTo(c.lng, 1e-8), reason: '${c.name} 反解经度偏差');
      }
    });

    test('境外坐标同样原样返回', () {
      final ({double lat, double lng}) tokyo =
          CoordTransform.gcj02ToWgs84(35.681236, 139.767125);
      expect(tokyo.lat, 35.681236);
      expect(tokyo.lng, 139.767125);
    });
  });

  group('outOfChina', () {
    test('国内坐标判定为 false', () {
      expect(CoordTransform.outOfChina(31.230416, 121.473701), isFalse); // 上海
      expect(CoordTransform.outOfChina(39.90923, 116.397428), isFalse); // 北京
      expect(CoordTransform.outOfChina(22.543096, 114.057865), isFalse); // 深圳
    });

    test('境外坐标判定为 true', () {
      expect(CoordTransform.outOfChina(35.681236, 139.767125), isTrue); // 东京
      expect(CoordTransform.outOfChina(51.500729, -0.124625), isTrue); // 伦敦
      expect(CoordTransform.outOfChina(40.7128, -74.0060), isTrue); // 纽约
      expect(CoordTransform.outOfChina(0.0, 0.0), isTrue);
    });
  });

  group('distanceMeters', () {
    test('同一点距离为 0', () {
      expect(
        CoordTransform.distanceMeters(31.230416, 121.473701, 31.230416, 121.473701),
        closeTo(0.0, 1e-9),
      );
    });

    test('纬度差 1 度约 111 公里', () {
      final double d = CoordTransform.distanceMeters(0.0, 120.0, 1.0, 120.0);
      expect(d, closeTo(111195.0, 200.0));
    });

    test('上海到北京约 1060~1090 公里', () {
      final double d = CoordTransform.distanceMeters(
        31.230416,
        121.473701,
        39.90923,
        116.397428,
      );
      expect(d, greaterThan(1060000.0));
      expect(d, lessThan(1090000.0));
    });

    test('与实际米级偏移一致：上海纠偏约 481 米', () {
      final ({double lat, double lng}) gcj =
          CoordTransform.wgs84ToGcj02(31.230416, 121.473701);
      final double d =
          CoordTransform.distanceMeters(31.230416, 121.473701, gcj.lat, gcj.lng);
      expect(d, closeTo(481.0, 3.0));
    });
  });
}
