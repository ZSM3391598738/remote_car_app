import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/telemetry.dart';

/// 压在地图上的实时信息浮层：车速 / 朝向 / 电量。
///
/// 设计原则：只占一条窄带，尽量不挡路；数据没到就显示 `--`，不闪空。
class MapInfoOverlay extends StatelessWidget {
  const MapInfoOverlay({
    super.key,
    required this.telemetry,
    this.approvalNumber,
    this.trackLabel,
  });

  final Telemetry telemetry;

  /// 高德审图号（法规要求对外透出，SDK 异步返回，可能为 null）
  final String? approvalNumber;

  /// 轨迹摘要文案，如 "最近 5 分钟 · 128 点"
  final String? trackLabel;

  static const List<String> _compass = <String>[
    '北',
    '东北',
    '东',
    '东南',
    '南',
    '西南',
    '西',
    '西北',
  ];

  /// 8 方位中文名（0° = 北，顺时针）
  static String compassLabel(double heading) {
    double h = heading % 360;
    if (h < 0) h += 360;
    final int index = ((h + 22.5) % 360 / 45).floor() % 8;
    return _compass[index];
  }

  @override
  Widget build(BuildContext context) {
    final bool hasData = telemetry.hasData;
    final double speedKmh = telemetry.speed * 3.6;
    final int battery = telemetry.battery.clamp(0, 100).toInt();

    final String footer = <String>[
      if (trackLabel != null) trackLabel!,
      if (approvalNumber != null) '审图号 $approvalNumber',
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xE00E1116),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              // ---------- 车速 ----------
              Expanded(
                child: _Cell(
                  label: '车速',
                  value: hasData ? telemetry.speed.toStringAsFixed(2) : '--',
                  unit: 'm/s',
                  hint: hasData ? '${speedKmh.toStringAsFixed(1)} km/h' : null,
                ),
              ),
              const _Divider(),
              // ---------- 朝向 ----------
              Expanded(
                child: _Cell(
                  label: '朝向',
                  value: hasData ? '${telemetry.heading.toStringAsFixed(0)}°' : '--',
                  unit: hasData ? compassLabel(telemetry.heading) : '',
                  leading: hasData
                      ? Transform.rotate(
                          angle: telemetry.heading * math.pi / 180,
                          child: const Icon(
                            Icons.navigation,
                            size: 13,
                            color: AppTheme.accent,
                          ),
                        )
                      : null,
                ),
              ),
              const _Divider(),
              // ---------- 电量 ----------
              Expanded(
                child: _BatteryCell(
                  level: hasData ? battery : null,
                ),
              ),
            ],
          ),
          if (footer.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              footer,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 9),
            ),
          ],
        ],
      ),
    );
  }
}

/// 一格数值（标签 + 大数字 + 小单位/补充说明）
class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.value,
    this.unit = '',
    this.hint,
    this.leading,
  });

  final String label;
  final String value;
  final String unit;
  final String? hint;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (leading != null) ...<Widget>[
              leading!,
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (unit.isNotEmpty) ...<Widget>[
              const SizedBox(width: 3),
              Text(
                unit,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 9,
                ),
              ),
            ],
          ],
        ),
        if (hint != null)
          Text(
            hint!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 9),
          ),
      ],
    );
  }
}

/// 电量格：百分比 + 一条细进度条，颜色随电量变化
class _BatteryCell extends StatelessWidget {
  const _BatteryCell({required this.level});

  final int? level;

  Color _color(int value) {
    if (value <= 20) return AppTheme.danger;
    if (value <= 50) return AppTheme.warning;
    return AppTheme.accent;
  }

  @override
  Widget build(BuildContext context) {
    final int? value = level;
    final Color color = value == null ? AppTheme.textSecondary : _color(value);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Text(
          '电量',
          style: TextStyle(color: AppTheme.textSecondary, fontSize: 10),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Text(
              value == null ? '--' : '$value%',
              style: TextStyle(
                color: value == null ? AppTheme.textPrimary : color,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: (value ?? 0) / 100,
                  minHeight: 4,
                  backgroundColor: AppTheme.surfaceHigh,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: AppTheme.border,
    );
  }
}
