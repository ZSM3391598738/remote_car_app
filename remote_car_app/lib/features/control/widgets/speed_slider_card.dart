import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// 速度滑块卡片：0~100，值会作为指令 `payload.speed` 下发。
///
/// 注意区分两个「速度」：
/// - 这里的滑块 = 你希望车跑多快（下发值）
/// - 地图页/状态栏里的车速 = 硬件上报的实际速度（遥测值）
class SpeedSliderCard extends StatelessWidget {
  const SpeedSliderCard({
    super.key,
    required this.speed,
    required this.onChanged,
    this.actualSpeed,
  });

  final double speed;
  final ValueChanged<double> onChanged;

  /// 硬件上报的实际车速（m/s），可为空
  final double? actualSpeed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              const Text(
                '指令速度',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
              ),
              const Spacer(),
              Text(
                speed.round().toString(),
                style: const TextStyle(
                  color: AppTheme.accent,
                  fontSize: 26,
                  height: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Text(
                ' / 100',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
              ),
            ],
          ),
          Slider(
            value: speed,
            min: 0,
            max: 100,
            divisions: 100,
            label: speed.round().toString(),
            onChanged: onChanged,
          ),
          Row(
            children: <Widget>[
              _Chip(text: '慢'),
              const Spacer(),
              Text(
                actualSpeed == null
                    ? '实际车速 --'
                    : '实际车速 ${actualSpeed!.toStringAsFixed(2)} m/s',
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
              ),
              const Spacer(),
              _Chip(text: '快'),
            ],
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
    );
  }
}
