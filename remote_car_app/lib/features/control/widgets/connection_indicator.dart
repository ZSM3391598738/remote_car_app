import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/connection_state.dart';

/// 连接状态对应的颜色（圆点 / 文字 / 边框统一用这一套）
Color connectionStatusColor(ConnectionStatus status) {
  return switch (status) {
    ConnectionStatus.connected => AppTheme.accent, // 绿：已连接
    ConnectionStatus.connecting => AppTheme.warning, // 黄：连接中
    ConnectionStatus.error => AppTheme.danger, // 红：异常 / 重连中
    ConnectionStatus.disconnected => AppTheme.textSecondary, // 灰：未连接
  };
}

/// 控制页顶部的连接状态条：颜色圆点 + 文字 + （必要时）重连信息与信号丢失提示。
///
/// 不加任何动画控制器，状态变化靠颜色和文案切换，避免多状态并存时视觉噪音。
class ConnectionIndicator extends StatelessWidget {
  const ConnectionIndicator({
    super.key,
    required this.status,
    required this.isMock,
    required this.signalLost,
    required this.endpoint,
    this.attempt = 0,
    this.retryIn,
    this.onRetry,
  });

  final ConnectionStatus status;

  /// 模拟模式（此时不发起真实连接，状态恒为已连接）
  final bool isMock;

  /// 超过 3 秒没收到遥测
  final bool signalLost;

  /// 当前目标地址，例如 ws://192.168.4.1:81/ws
  final String endpoint;

  /// 已重连次数
  final int attempt;

  /// 下次重连等待时间
  final Duration? retryIn;

  /// 「立即重试」回调（仅 error 状态显示）
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final Color color = connectionStatusColor(status);
    final String title = isMock ? '模拟数据源' : status.label;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (signalLost || status == ConnectionStatus.error)
              ? AppTheme.danger
              : AppTheme.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _StatusDot(color: color),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              _Tag(
                text: isMock ? '模拟' : '真实',
                color: isMock ? AppTheme.warning : AppTheme.accent,
              ),
              const Spacer(),
              if (status == ConnectionStatus.error && onRetry != null)
                GestureDetector(
                  onTap: onRetry,
                  behavior: HitTestBehavior.opaque,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text(
                      '立即重试',
                      style: TextStyle(
                        color: AppTheme.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isMock ? '本地生成数据 · 500ms/帧' : endpoint,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (!isMock && status == ConnectionStatus.connecting)
            const _SubLine(icon: Icons.sync, text: '正在建立连接…', color: AppTheme.warning),
          if (!isMock && status == ConnectionStatus.error)
            _SubLine(
              icon: Icons.autorenew,
              text: retryIn == null
                  ? '第 $attempt 次重连'
                  : '第 $attempt 次重连 · 约 ${retryIn!.inSeconds} 秒后重试',
              color: AppTheme.danger,
            ),
          if (signalLost)
            const _SubLine(
              icon: Icons.wifi_off_rounded,
              text: '信号丢失：超过 3 秒未收到遥测数据',
              color: AppTheme.danger,
            ),
        ],
      ),
    );
  }
}

/// 带光晕的状态圆点
class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withAlpha(60),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      ),
    );
  }
}

/// 小标签（模拟 / 真实）
class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// 状态条下方的补充说明行
class _SubLine extends StatelessWidget {
  const _SubLine({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 11)),
          ),
        ],
      ),
    );
  }
}
