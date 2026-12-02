import 'package:amap_flutter_base/amap_flutter_base.dart';
import 'package:amap_flutter_map/amap_flutter_map.dart';

/// 高德地图配置。
///
/// **Key 不进仓库**：这里只从编译期变量读，不写死任何 key。
///
/// 两种注入方式（任选其一）：
/// ```bash
/// # 1) 命令行直接传
/// flutter run --dart-define=AMAP_ANDROID_KEY=你的AndroidKey \
///             --dart-define=AMAP_IOS_KEY=你的iOSKey
///
/// # 2) 用文件传（推荐，key 不会出现在 shell 历史里）
/// #    amap_keys.json: {"AMAP_ANDROID_KEY":"...","AMAP_IOS_KEY":"..."}
/// flutter run --dart-define-from-file=amap_keys.json
/// ```
/// 也可以只走原生配置（AndroidManifest 的 meta-data / iOS 的 AMapServices），
/// 那样 Dart 侧留空同样能出图。详见 docs/amap_setup.md。
class AmapConfig {
  AmapConfig._();

  static const String androidKey =
      String.fromEnvironment('AMAP_ANDROID_KEY', defaultValue: '');

  static const String iosKey =
      String.fromEnvironment('AMAP_IOS_KEY', defaultValue: '');

  /// 是否已经在 Dart 侧配了 key（原生侧配了也算，但那只有原生知道）
  static bool get hasDartKey => androidKey.isNotEmpty || iosKey.isNotEmpty;

  /// 传给 [AMapWidget] 的 key；没配就返回 null，交给原生配置兜底。
  ///
  /// 缓存成同一个实例：`AMapWidget` 每帧都可能重建（Marker 动画约 25fps），
  /// 每次新建对象虽然值相等，但少造一个对象少一次比较，也更稳。
  static final AMapApiKey? _apiKey = _buildApiKey();

  static AMapApiKey? get apiKey => _apiKey;

  static AMapApiKey? _buildApiKey() {
    if (!hasDartKey) return null;
    return AMapApiKey(
      androidKey: androidKey.isEmpty ? null : androidKey,
      iosKey: iosKey.isEmpty ? null : iosKey,
    );
  }

  /// 合规声明 —— **必须设置**，否则高德 SDK 按《个人信息保护法》要求直接不工作，
  /// 表现就是地图一片白（3.0.0 起强制）。正式上架前请替换成真实的隐私弹窗流程，
  /// 在用户点击"同意"之后再把 hasAgree 置为 true。
  static const AMapPrivacyStatement privacy = AMapPrivacyStatement(
    hasContains: true,
    hasShow: true,
    hasAgree: true,
  );

  /// 首次进入地图（还没收到遥测）时的缩放级别，看城市街区够用
  static const double initialZoom = 16.0;

  /// 跟随车辆时的缩放级别：17.5 大约能看清路口和车道
  static const double vehicleZoom = 17.5;

  /// 轨迹线宽（逻辑像素 / dp）
  static const double trackWidth = 6.0;

  /// 轨迹颜色（半透明青绿，压在路面上不挡底图）
  static const int trackColor = 0xCC35D0A5;

  /// 相机跟随的动画时长，建议 ≤ 遥测间隔（500ms），避免动画排队
  static const Duration cameraAnim = Duration(milliseconds: 500);

  /// 触发 moveCamera 后，这段时间内忽略相机回调，避免把自己的动画误判成用户拖动
  static const Duration cameraSuppress = Duration(milliseconds: 900);

  /// 相机中心离车辆超过这个距离（米）才认定是「用户在拖动地图」
  static const double userDragThresholdMeters = 25.0;
}
