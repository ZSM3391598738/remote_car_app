import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:amap_flutter_map/amap_flutter_map.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// 车辆 Marker 图标工厂。
///
/// 为什么用代码画而不是放 PNG 资源：
/// 1. 免去 assets 配置，也不用为 2x/3x 准备三套图
/// 2. 图标颜色直接跟随主题色，改主题不用重新导图
///
/// 生成的图是「正北朝上」的导航箭头，配合 `Marker.rotation = heading`
/// 顺时针旋转，就是车里那个指哪走哪的效果。
class VehicleMarkerIcon {
  VehicleMarkerIcon._();

  /// 图标画布尺寸（px）。108 在 3x 屏上显示约 36dp，够清晰也不糊
  static const double _size = 108.0;

  /// 画一次就缓存：BitmapDescriptor 每帧重建会让原生侧反复解码 PNG
  static BitmapDescriptor? _cache;

  static Future<BitmapDescriptor> load({Color color = AppTheme.accent}) async {
    final BitmapDescriptor? cached = _cache;
    if (cached != null) return cached;

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder, Rect.fromLTWH(0, 0, _size, _size));
    _paint(canvas, color);

    final ui.Picture picture = recorder.endRecording();
    final ui.Image image =
        await picture.toImage(_size.toInt(), _size.toInt());
    final ByteData? data =
        await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();

    // 兜底：万一编码失败（极少见），退回高德自带图标，不至于整个 Marker 消失
    final BitmapDescriptor icon = data == null
        ? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen)
        : BitmapDescriptor.fromBytes(data.buffer.asUint8List());

    _cache = icon;
    return icon;
  }

  static void _paint(Canvas canvas, Color color) {
    const double center = _size / 2;
    const Offset c = Offset(center, center);

    // 1) 外圈光晕：让箭头在花花绿绿的底图上也看得清
    canvas.drawCircle(c, _size * 0.46, Paint()..color = const Color(0x26FFFFFF));
    canvas.drawCircle(c, _size * 0.40, Paint()..color = const Color(0x33000000));

    // 2) 箭头（默认朝上 = 正北）
    final Path arrow = Path()
      ..moveTo(center, center - _size * 0.33) // 顶点
      ..lineTo(center + _size * 0.23, center + _size * 0.27) // 右下
      ..lineTo(center, center + _size * 0.13) // 尾部内凹
      ..lineTo(center - _size * 0.23, center + _size * 0.27) // 左下
      ..close();

    canvas.drawPath(arrow, Paint()..color = color);
    canvas.drawPath(
      arrow,
      Paint()
        ..color = const Color(0xFF06231C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _size * 0.05
        ..strokeJoin = StrokeJoin.round,
    );
  }
}
