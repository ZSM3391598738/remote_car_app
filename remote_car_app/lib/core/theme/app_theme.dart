import 'package:flutter/material.dart';

/// 全局暗色主题（遥控类 App 常见做法：暗背景 + 高对比状态色，户外看屏幕更清楚）
class AppTheme {
  AppTheme._();

  // ---------- 基础色板 ----------
  static const Color background = Color(0xFF0E1116);
  static const Color surface = Color(0xFF171B22);
  static const Color surfaceHigh = Color(0xFF1F242C);
  static const Color border = Color(0xFF262C36);
  static const Color accent = Color(0xFF35D0A5); // 主色：青绿，正常/在线状态
  static const Color warning = Color(0xFFFFC24B); // 警告：电量偏低
  static const Color danger = Color(0xFFFF5A5A); // 危险：低电量 / 停止
  static const Color textPrimary = Color(0xFFE9ECF1);
  static const Color textSecondary = Color(0xFF8D97A5);

  static ThemeData dark() {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
    ).copyWith(
      primary: accent,
      secondary: accent,
      surface: surface,
      error: danger,
      onSurface: textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: Color(0x2635D0A5),
        height: 64,
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: surfaceHigh,
        thumbColor: accent,
        overlayColor: Color(0x1A35D0A5),
        trackHeight: 6,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: surfaceHigh,
        contentTextStyle: TextStyle(color: textPrimary, fontSize: 13),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
