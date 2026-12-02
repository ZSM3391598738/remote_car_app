import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/vehicle_command.dart';

/// 指令发送结果条：显示「已发送 seq=N」以及方向/速度/时间。
///
/// 数据全部来自 ControlProvider，组件本身无状态。
class CommandFeedbackBar extends StatelessWidget {
  const CommandFeedbackBar({
    super.key,
    this.lastResult,
    this.lastSeq,
    this.lastDirection,
    this.lastSentSpeed,
    this.lastSentAt,
    this.sending = false,
  });

  final String? lastResult;
  final int? lastSeq;
  final DriveDirection? lastDirection;
  final int? lastSentSpeed;
  final DateTime? lastSentAt;
  final bool sending;

  @override
  Widget build(BuildContext context) {
    final bool hasSent = lastSeq != null;
    final bool failed = (lastResult ?? '').startsWith('发送失败');
    final Color color = failed ? AppTheme.danger : AppTheme.accent;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: failed ? AppTheme.danger : AppTheme.border),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 18,
            height: 18,
            child: sending
                ? const CircularProgressIndicator(strokeWidth: 2, color: AppTheme.textSecondary)
                : Icon(
                    hasSent ? (failed ? Icons.error_outline : Icons.check_circle_outline) : Icons.terminal,
                    size: 18,
                    color: hasSent ? color : AppTheme.textSecondary,
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  lastResult ?? '尚未发送指令',
                  style: TextStyle(
                    color: hasSent ? AppTheme.textPrimary : AppTheme.textSecondary,
                    fontSize: 13,
                    fontWeight: hasSent ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (hasSent && !failed)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '${lastDirection?.label ?? '-'} · 速度 ${lastSentSpeed ?? '-'}'
                      '${lastSentAt == null ? '' : ' · ${_fmtTime(lastSentAt!)}'}',
                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
          if (hasSent && !failed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0x1A35D0A5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'seq=$lastSeq',
                style: const TextStyle(
                  color: AppTheme.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// HH:mm:ss
  String _fmtTime(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}
