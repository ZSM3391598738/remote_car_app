import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/vehicle_command.dart';
import '../../data/services/connection_manager.dart';
import '../telemetry/telemetry_provider.dart';
import 'control_provider.dart';
import 'widgets/command_feedback_bar.dart';
import 'widgets/connection_indicator.dart';
import 'widgets/direction_pad.dart';
import 'widgets/speed_slider_card.dart';
import 'widgets/status_bars.dart';

/// 控制页（Tab 2）：连接状态 + 方向控制区 + 速度滑块 + 电量/信号条 + 发送结果
///
/// 注意：本页没有任何 WebSocket / channel 相关代码，连接信息全部来自
/// [ConnectionManager] 暴露的只读字段。
class ControlPage extends StatelessWidget {
  const ControlPage({super.key});

  /// 按钮点击 → 交给 Provider 发指令 → 弹一条「已发送 seq=N」提示
  Future<void> _handleCommand(BuildContext context, DriveDirection direction) async {
    final ControlProvider control = context.read<ControlProvider>();
    // 先拿到 messenger，await 之后不再依赖 context（页面可能已被切走）
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    await control.sendCommand(direction);

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(control.lastResult ?? ''),
          duration: const Duration(milliseconds: 1200),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final ControlProvider control = context.watch<ControlProvider>();
    final TelemetryProvider telemetryProvider = context.watch<TelemetryProvider>();
    final ConnectionManager connection = context.watch<ConnectionManager>();
    final telemetry = telemetryProvider.latest;

    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: <Widget>[
          // ---------- 连接状态（圆点 + 文字） ----------
          ConnectionIndicator(
            status: connection.status,
            isMock: connection.isMock,
            signalLost: connection.signalLost,
            endpoint: connection.endpoint,
            attempt: connection.reconnectAttempt,
            retryIn: connection.nextRetryIn,
            onRetry: connection.retryNow,
          ),
          const SizedBox(height: 12),

          CommandFeedbackBar(
            lastResult: control.lastResult,
            lastSeq: control.lastSeq,
            lastDirection: control.lastDirection,
            lastSentSpeed: control.lastSentSpeed,
            lastSentAt: control.lastSentAt,
            sending: control.sending,
          ),
          const SizedBox(height: 14),

          // ---------- 方向控制区 ----------
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Text(
                      '方向控制',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      control.blockReason,
                      style: TextStyle(
                        color: control.canSend ? AppTheme.textSecondary : AppTheme.warning,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Center(
                  // 限制最大尺寸，横屏/平板下不会把按钮拉得过大
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 300),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: DirectionPad(
                        // 重连期间 / 未连接时置灰并禁止点击
                        enabled: control.canSend,
                        activeDirection: control.lastDirection,
                        onCommand: (DriveDirection direction) =>
                            _handleCommand(context, direction),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ---------- 速度滑块 ----------
          SpeedSliderCard(
            speed: control.speed,
            onChanged: control.setSpeed,
            actualSpeed: telemetry.hasData ? telemetry.speed : null,
          ),
          const SizedBox(height: 14),

          // ---------- 电量 / 信号 ----------
          StatusBars(
            battery: telemetry.hasData ? telemetry.battery : null,
            rssi: telemetry.hasData ? telemetry.rssi : null,
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              const Icon(Icons.info_outline, size: 13, color: AppTheme.textSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  connection.isMock
                      ? '模拟模式：指令不会真的发出去，只在控制台打印 JSON 报文'
                      : '真实模式：指令经 WebSocket 发往 ${connection.endpoint}',
                  style: TextStyle(
                    color: AppTheme.textSecondary.withAlpha(200),
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
