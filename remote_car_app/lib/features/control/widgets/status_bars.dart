import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// 电量与信号强度显示条。
///
/// 都是"条状"指标：电量用水平进度条，信号用 4 格阶梯条（更像手机状态栏）。
/// 数据为 null 时显示 "--"，不会出现假数据。
class StatusBars extends StatelessWidget {
  const StatusBars({super.key, this.battery, this.rssi});

  /// 电量百分比 0~100
  final int? battery;

  /// 信号强度 dBm（-40 强 ~ -90 弱）
  final int? rssi;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: <Widget>[
          _BatteryRow(battery: battery),
          const SizedBox(height: 14),
          _RssiRow(rssi: rssi),
        ],
      ),
    );
  }
}

/// 电量行
class _BatteryRow extends StatelessWidget {
  const _BatteryRow({required this.battery});

  final int? battery;

  @override
  Widget build(BuildContext context) {
    final int? value = battery;
    // 电量分档配色：>50 正常（青绿），>20 警告（黄），<=20 危险（红）
    final Color color = value == null
        ? AppTheme.textSecondary
        : (value > 50
            ? AppTheme.accent
            : (value > 20 ? AppTheme.warning : AppTheme.danger));

    return Row(
      children: <Widget>[
        Icon(
          value != null && value <= 20
              ? Icons.battery_alert_outlined
              : Icons.battery_std_outlined,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 8),
        const SizedBox(
          width: 32,
          child: Text('电量', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value == null ? 0.0 : value.clamp(0, 100) / 100.0,
              minHeight: 8,
              backgroundColor: AppTheme.surfaceHigh,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 42,
          child: Text(
            value == null ? '--' : '$value%',
            textAlign: TextAlign.right,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// 信号行
class _RssiRow extends StatelessWidget {
  const _RssiRow({required this.rssi});

  final int? rssi;

  /// 把 dBm 映射成 0~4 格
  int get _level {
    final int? value = rssi;
    if (value == null) return 0;
    if (value >= -55) return 4;
    if (value >= -65) return 3;
    if (value >= -75) return 2;
    if (value >= -85) return 1;
    return 0;
  }

  String get _levelText {
    switch (_level) {
      case 4:
        return '强';
      case 3:
        return '良';
      case 2:
        return '中';
      case 1:
        return '弱';
      default:
        return '极弱';
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color color = _level >= 3
        ? AppTheme.accent
        : (_level == 2 ? AppTheme.warning : AppTheme.danger);

    return Row(
      children: <Widget>[
        Icon(Icons.wifi_outlined, size: 18, color: color),
        const SizedBox(width: 8),
        const SizedBox(
          width: 32,
          child: Text('信号', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
        ),
        // 4 格阶梯条
        Row(
          children: List<Widget>.generate(4, (int index) {
            final bool active = index < _level;
            return Container(
              width: 12,
              height: 6.0 + index * 4,
              margin: const EdgeInsets.only(right: 3),
              decoration: BoxDecoration(
                color: active ? color : AppTheme.surfaceHigh,
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        ),
        const Spacer(),
        SizedBox(
          width: 78,
          child: Text(
            rssi == null ? '--' : '$rssi dBm · $_levelText',
            textAlign: TextAlign.right,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
