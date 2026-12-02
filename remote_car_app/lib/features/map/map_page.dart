import 'package:amap_flutter_base/amap_flutter_base.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config/amap_config.dart';
import '../../core/services/location_permission_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/connection_state.dart';
import '../../data/services/connection_manager.dart';
import '../settings/settings_provider.dart';
import '../telemetry/telemetry_provider.dart';
import 'map_view_provider.dart';
import 'models/track_point.dart';
import 'widgets/mode_switch.dart';
import 'widgets/vehicle_map.dart';

/// 地图页（Tab 1）
///
/// 结构：数据源开关 →（Key 未配置时）提示条 → 高德地图 → 状态页脚。
/// 地图相关的一切（Marker、轨迹、相机跟随）都在 [VehicleMap] 里，
/// 本页只负责把 Provider 的数据喂进去，并处理定位权限的申请时机。
class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  LocationPermissionState? _permission;
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    // 等首帧渲染完再弹权限框，避免启动瞬间盖住界面
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensurePermission());
  }

  Future<void> _ensurePermission() async {
    if (!mounted || _requesting) return;
    setState(() => _requesting = true);
    final LocationPermissionState state = await LocationPermissionService.request();
    if (!mounted) return;
    setState(() {
      _permission = state;
      _requesting = false;
    });
  }

  Future<void> _openSystemSettings() async {
    await LocationPermissionService.openSettings();
    if (!mounted) return;
    // 从设置页回来时刷新一下状态
    final LocationPermissionState state = await LocationPermissionService.check();
    if (!mounted) return;
    setState(() => _permission = state);
  }

  /// 切换模拟 / 真实模式：先切数据源，再把选择记住
  Future<void> _handleModeChanged(BuildContext context, LinkMode mode) async {
    final ConnectionManager connection = context.read<ConnectionManager>();
    final SettingsProvider settings = context.read<SettingsProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    connection.setMode(mode);
    await settings.saveMode(mode);

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            mode == LinkMode.real
                ? '已切换到真实模式，正在连接 ${connection.endpoint}'
                : '已切换到模拟模式',
          ),
          duration: const Duration(milliseconds: 1600),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final TelemetryProvider telemetryProvider =
        context.watch<TelemetryProvider>();
    final ConnectionManager connection = context.watch<ConnectionManager>();
    final MapViewProvider mapView = context.watch<MapViewProvider>();
    final TrackPoint? vehicle = mapView.vehicle;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          children: <Widget>[
            _DataSourceCard(
              connection: connection,
              onModeChanged: (LinkMode mode) => _handleModeChanged(context, mode),
            ),

            // Key 没配时地图模块已被安全关闭，把原因和补救办法说清楚
            if (!AmapConfig.hasDartKey) ...<Widget>[
              const SizedBox(height: 8),
              const _KeyMissingBanner(),
            ],

            const SizedBox(height: 12),

            // ---------- 地图 ----------
            // ⚠️ Key 没配时**绝不创建 AMapWidget**。
            // 高德 3dmap 8.1.0 拿不到 key 时不是"白屏"，而是在原生层直接崩，
            // 手机上表现为「xxx 发生崩溃 / 已停止运行」的系统弹窗，Dart 侧完全拦不住。
            // 所以这里退化成占位页：地图不可用，但控制页、连接、遥测照常工作。
            Expanded(
              child: AmapConfig.hasDartKey
                  ? VehicleMap(
                      telemetry: telemetryProvider.latest,
                      target: vehicle == null
                          ? null
                          : LatLng(vehicle.lat, vehicle.lng),
                      track: mapView.track,
                      trackLabel: '最近 ${mapView.windowLabel}',
                      following: mapView.following,
                      onFollowPaused: mapView.pauseFollowing,
                      onRecenter: mapView.resumeFollowing,
                    )
                  : const _MapUnavailablePlaceholder(),
            ),

            const SizedBox(height: 8),

            _Footer(
              connection: connection,
              frameCount: telemetryProvider.sampleCount,
              trackCount: mapView.trackPointCount,
              following: mapView.following,
            ),

            if (_permission != null && !_permission!.isGranted) ...<Widget>[
              const SizedBox(height: 6),
              _PermissionHint(
                state: _permission!,
                onRequest: _ensurePermission,
                onOpenSettings: _openSystemSettings,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 数据源卡片（模拟 / 真实）
class _DataSourceCard extends StatelessWidget {
  const _DataSourceCard({required this.connection, required this.onModeChanged});

  final ConnectionManager connection;
  final ValueChanged<LinkMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                '数据源',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                connection.isMock ? '本地模拟，无需硬件' : connection.endpoint,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const Spacer(),
          ModeSwitch(mode: connection.mode, onChanged: onModeChanged),
        ],
      ),
    );
  }
}

/// 高德 Key 缺失提示
class _KeyMissingBanner extends StatelessWidget {
  const _KeyMissingBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0x1AFFC24B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x66FFC24B)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.vpn_key_outlined, size: 14, color: AppTheme.warning),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              '未配置高德 Key，地图模块已安全关闭（这样 App 不会启动崩溃）。'
              '配置后重新构建即可出图：仓库 Settings → Secrets 加 AMAP_ANDROID_KEY，'
              '详细步骤见 docs/amap_setup.md',
              style: TextStyle(
                color: AppTheme.warning,
                fontSize: 10.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 地图不可用时的占位（没配高德 Key）
///
/// 为什么要有这个占位：高德 SDK 拿不到 key 会在原生层崩溃，导致整个 App 起不来。
/// 「不创建地图」比「让地图白屏」重要得多，所以 Key 缺失时用这个占位顶掉地图区域。
class _MapUnavailablePlaceholder extends StatelessWidget {
  const _MapUnavailablePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.map_outlined,
                size: 44,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(height: 14),
              const Text(
                '地图未启用',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '没有配置高德 Key。为了不让 App 启动就崩溃，\n地图模块已被安全关闭。\n\n'
                '控制页的方向键、速度、电量、信号、连接状态均可正常使用。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11.5,
                  height: 1.7,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 页脚：数据状态 + 轨迹点数
class _Footer extends StatelessWidget {
  const _Footer({
    required this.connection,
    required this.frameCount,
    required this.trackCount,
    required this.following,
  });

  final ConnectionManager connection;
  final int frameCount;
  final int trackCount;
  final bool following;

  @override
  Widget build(BuildContext context) {
    final String source =
        connection.isMock ? 'Mock 数据 · 500ms/帧' : '真实数据 · ${connection.status.label}';
    return Row(
      children: <Widget>[
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            color: AppTheme.accent,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '$source · 已收 $frameCount 帧 · 轨迹 $trackCount 点'
            '${following ? ' · 跟随中' : ' · 已暂停跟随'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 10.5,
            ),
          ),
        ),
      ],
    );
  }
}

/// 定位权限提示条
class _PermissionHint extends StatelessWidget {
  const _PermissionHint({
    required this.state,
    required this.onRequest,
    required this.onOpenSettings,
  });

  final LocationPermissionState state;
  final Future<void> Function() onRequest;
  final Future<void> Function() onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final bool toSettings = state.needsSystemSettings;
    final String action = toSettings ? '去设置' : '授权';
    final String text = toSettings
        ? '定位权限已被永久拒绝，只能在系统设置里开启'
        : '未授权定位：不影响车辆位置（来自遥测），仅"我的位置"不可用';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.location_off_outlined,
              size: 14, color: AppTheme.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 10,
                height: 1.35,
              ),
            ),
          ),
          TextButton(
            onPressed: toSettings ? onOpenSettings : onRequest,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.accent,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              action,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
