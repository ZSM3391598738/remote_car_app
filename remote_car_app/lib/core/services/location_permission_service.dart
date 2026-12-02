import 'package:permission_handler/permission_handler.dart';

/// 定位权限的四种结果（把 permission_handler 的状态收敛成 UI 好用的枚举）
enum LocationPermissionState {
  /// 已授权（含 iOS 的"使用期间"与 limited）
  granted,

  /// 本次拒绝，下次还能再弹
  denied,

  /// 永久拒绝，只能引导用户去系统设置里开
  permanentlyDenied,

  /// 被家长控制 / 设备策略限制，无法申请
  restricted,

  /// 平台不支持或插件调用异常（例如桌面端调试）
  unavailable,
}

extension LocationPermissionStateX on LocationPermissionState {
  bool get isGranted => this == LocationPermissionState.granted;

  /// 是否应该在 UI 上提示"去设置里开"
  bool get needsSystemSettings =>
      this == LocationPermissionState.permanentlyDenied;

  String get label {
    switch (this) {
      case LocationPermissionState.granted:
        return '定位已授权';
      case LocationPermissionState.denied:
        return '定位未授权';
      case LocationPermissionState.permanentlyDenied:
        return '定位被永久拒绝';
      case LocationPermissionState.restricted:
        return '定位被系统限制';
      case LocationPermissionState.unavailable:
        return '定位不可用';
    }
  }
}

/// 定位权限服务。
///
/// 说明一个容易混淆的点：**车辆位置来自 ESP32 遥测，不依赖手机 GPS**，
/// 所以即使用户拒绝定位权限，地图和车辆 Marker 也照常工作。
/// 这里申请权限是为了两件事：
/// 1. 高德 SDK 的「我的位置」小蓝点（对比车辆位置与操作者位置）
/// 2. 后续可能加入的"导航到车辆"功能
///
/// Android 需要 `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION`，
/// iOS 需要 `NSLocationWhenInUseUsageDescription`，见 docs/amap_setup.md。
class LocationPermissionService {
  LocationPermissionService._();

  /// 只查询，不弹窗
  static Future<LocationPermissionState> check() async {
    try {
      return _map(await Permission.locationWhenInUse.status);
    } catch (_) {
      return LocationPermissionState.unavailable;
    }
  }

  /// 查询并在需要时弹窗申请（应在用户可见的页面上调用）
  static Future<LocationPermissionState> request() async {
    try {
      final PermissionStatus status = await Permission.locationWhenInUse.status;
      if (status.isGranted || status.isLimited) {
        return LocationPermissionState.granted;
      }
      if (status.isPermanentlyDenied) {
        return LocationPermissionState.permanentlyDenied;
      }
      return _map(await Permission.locationWhenInUse.request());
    } catch (_) {
      return LocationPermissionState.unavailable;
    }
  }

  /// 跳到系统设置页（永久拒绝时唯一的解法）
  static Future<bool> openSettings() async {
    try {
      return await openAppSettings();
    } catch (_) {
      return false;
    }
  }

  static LocationPermissionState _map(PermissionStatus status) {
    if (status.isGranted || status.isLimited) {
      return LocationPermissionState.granted;
    }
    if (status.isPermanentlyDenied) {
      return LocationPermissionState.permanentlyDenied;
    }
    if (status.isRestricted) {
      return LocationPermissionState.restricted;
    }
    if (status.isDenied) return LocationPermissionState.denied;
    return LocationPermissionState.unavailable;
  }
}
