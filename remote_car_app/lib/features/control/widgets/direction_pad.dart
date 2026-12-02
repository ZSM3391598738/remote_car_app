import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/vehicle_command.dart';

/// 方向控制区：十字形布局的 5 个按钮（前进 / 后退 / 左转 / 右转 / 停止）。
///
/// 纯 UI 组件，不含任何业务逻辑：点一下就把方向抛给外部回调，
/// 由 ControlPage 转交给 ControlProvider 发指令。
class DirectionPad extends StatelessWidget {
  const DirectionPad({
    super.key,
    required this.onCommand,
    this.enabled = true,
    this.activeDirection,
  });

  /// 按钮点击回调
  final ValueChanged<DriveDirection> onCommand;

  /// 为 false 时全部按钮置灰（例如正在发送中）
  final bool enabled;

  /// 最近一次点击的方向，用于高亮反馈
  final DriveDirection? activeDirection;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Expanded(
          child: Row(
            children: <Widget>[
              const Expanded(child: SizedBox.shrink()),
              _cell(DriveDirection.forward, Icons.keyboard_arrow_up_rounded),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
        ),
        Expanded(
          child: Row(
            children: <Widget>[
              _cell(DriveDirection.left, Icons.keyboard_arrow_left_rounded),
              _cell(DriveDirection.stop, Icons.stop_rounded),
              _cell(DriveDirection.right, Icons.keyboard_arrow_right_rounded),
            ],
          ),
        ),
        Expanded(
          child: Row(
            children: <Widget>[
              const Expanded(child: SizedBox.shrink()),
              _cell(DriveDirection.backward, Icons.keyboard_arrow_down_rounded),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cell(DriveDirection direction, IconData icon) {
    final bool highlighted = activeDirection == direction;
    final bool isStop = direction == DriveDirection.stop;

    // 配色：停止按钮用红色系，其余用主色；高亮时整块变实心
    final Color accentColor = isStop ? AppTheme.danger : AppTheme.accent;
    final Color background = highlighted
        ? (isStop ? const Color(0x33FF5A5A) : const Color(0x3335D0A5))
        : AppTheme.surfaceHigh;
    final Color borderColor = highlighted ? accentColor : AppTheme.border;

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Material(
          color: enabled ? background : AppTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? () => onCommand(direction) : null,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    icon,
                    size: 28,
                    color: enabled ? accentColor : AppTheme.textSecondary,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    direction.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: enabled ? AppTheme.textPrimary : AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
