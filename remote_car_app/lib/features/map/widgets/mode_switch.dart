import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/connection_state.dart';

/// 模拟 / 真实 模式切换开关。
///
/// 自己画的胶囊分段控件（不依赖 SegmentedButton），保证在 Flutter 3.x 各小版本表现一致。
class ModeSwitch extends StatelessWidget {
  const ModeSwitch({
    super.key,
    required this.mode,
    required this.onChanged,
    this.enabled = true,
  });

  final LinkMode mode;
  final ValueChanged<LinkMode> onChanged;

  /// 切换过程中可禁用，避免连点
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTheme.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: LinkMode.values.map((LinkMode item) {
          final bool selected = item == mode;
          return GestureDetector(
            onTap: (enabled && !selected) ? () => onChanged(item) : null,
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              alignment: Alignment.center,
              constraints: const BoxConstraints(minWidth: 54),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: selected ? AppTheme.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                item.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? const Color(0xFF06231C)
                      : (enabled ? AppTheme.textSecondary : AppTheme.border),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
