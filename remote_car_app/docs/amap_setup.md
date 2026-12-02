# 高德地图接入配置（amap_flutter_map）

本工程只提交 `lib/` 与 `test/`，**没有提交 `android/` `ios/` 壳**（避免携带过期模板）。
下面所有原生配置，都在你用 `flutter create` 生成壳之后照着改一遍即可，一次配好长期有效。

```bash
cd D:/workwuddy/app
flutter create --org com.example --project-name remote_car_app remote_car_tmp
cp -r remote_car_tmp/android remote_car_tmp/ios remote_car_app/
rm -rf remote_car_tmp
cd remote_car_app && flutter pub get
```

---

## 1. 申请 Key（必须先做，否则地图白屏）

到 [高德开放平台控制台](https://console.amap.com/dev/key/app) → 创建应用 → 添加 Key → 选择 **Android 平台**：

| 表单项 | 填什么 |
|---|---|
| Key 名称 | 随便，如 `remote_car` |
| 发布版安全码 SHA1 | 见下方命令 |
| 调试版安全码 SHA1 | 同上（调试也用同一个） |
| PackageName | `com.example.remote_car_app` |

取 SHA1（Windows / Git Bash）：

```bash
# 调试签名（默认 debug.keystore）
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android | grep SHA1
```

> ⚠️ 换了签名（比如后来加了 release 签名）就必须回控制台补一个新的 SHA1，否则地图会白屏、
> 日志里出现 `INVALID_USER_SCODE`。这是最常见的"代码没问题但地图不出来"的原因。

iOS 需要单独再建一个 **iOS 平台** 的 Key（Bundle ID 填同一个 `com.example.remote_car_app`）。

---

## 2. Android 配置

### 2.1 `android/app/src/main/AndroidManifest.xml`

在 `<manifest>` 内、`<application>` **之前**加权限（`INTERNET` 之前接 WebSocket 时应该已经有了）：

```xml
<uses-permission android:name="android.permission.INTERNET" />
<!-- 定位权限：高德 SDK 需要；ACCESS_FINE_LOCATION 是精确位置 -->
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<!-- 高德 SDK 内部做网络定位/瓦片下载会用到 -->
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.ACCESS_WIFI_STATE" />
<uses-permission android:name="android.permission.CHANGE_WIFI_STATE" />
```

在 `<application>` 内加 Key（用 `--dart-define` 传 key 的话这一步可以跳过，二选一即可）：

```xml
<meta-data
    android:name="com.amap.api.v2.apikey"
    android:value="你的AndroidKey" />
```

### 2.2 `android/app/build.gradle`（或 `.kts`）

```gradle
android {
    defaultConfig {
        minSdkVersion 21          // 高德 3D 地图 SDK 最低 21
        // 高德只提供这几种 ABI 的 so，显式声明可以减小包体
        ndk {
            abiFilters "armeabi-v7a", "arm64-v8a", "x86_64"
        }
    }
}
```

### 2.3 ⚠️ AGP 8 必加：老插件没有 namespace

`amap_flutter_map 3.0.0` 发布于 2021-11，`build.gradle` 里没有 `namespace` 字段。
用 AGP 8.x（Flutter 3.16+ 默认）会在 `flutter run` 阶段直接报：

```
Namespace not specified. Specify a namespace in the module's build file.
```

在 **项目级** `android/build.gradle` 末尾补：

```gradle
subprojects {
    afterEvaluate { project ->
        if (project.hasProperty('android')) {
            project.android {
                if (namespace == null) {
                    namespace project.group
                }
            }
        }
    }
}
```

如果模板是 Kotlin DSL（`android/build.gradle.kts`），用这段：

```kotlin
subprojects {
    afterEvaluate {
        extensions.findByName("android")?.let { ext ->
            val base = ext as com.android.build.gradle.BaseExtension
            if (base.namespace == null) {
                base.namespace = project.group.toString()
            }
        }
    }
}
```

---

## 3. iOS 配置

### 3.1 `ios/Runner/Info.plist`

```xml
<key>NSLocationWhenInUseUsageDescription</key>
<string>需要定位权限以在地图上显示你的位置，便于与车辆位置对照</string>
```

### 3.2 Key 注入（两种方式选一）

**A. Dart 侧传（推荐，和 Android 保持一致）**

```bash
flutter run --dart-define=AMAP_IOS_KEY=你的iOSKey
```

**B. 原生侧设置**，`ios/Runner/AppDelegate.swift`：

```swift
import AMapFoundationKit

func application(_ application: UIApplication,
                 didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
  AMapServices.shared().apiKey = "你的iOSKey"
  return super.application(application, didFinishLaunchingWithOptions: launchOptions)
}
```

### 3.3 Podfile

```ruby
platform :ios, '11.0'
```

> ⚠️ iOS 端已知风险：插件 podspec 锁的 `AMap3DMap` 是 7.x，新版 Xcode / CocoaPods 上
> `pod install` 可能失败或编译报错。补救顺序：
> 1. `cd ios && pod repo update && pod install --repo-update`
> 2. 仍失败 → 在 Podfile 里显式提升 `pod 'AMap3DMap', '~> 9.0'`（或用 `post_install` 改版本）
> 3. 长期方案：fork 一份插件改 podspec，用 `dependency_overrides` 指向自己的仓库

---

## 4. 运行

```bash
# 只跑 Android
flutter run --dart-define=AMAP_ANDROID_KEY=你的AndroidKey

# 两个平台都配
flutter run \
  --dart-define=AMAP_ANDROID_KEY=你的AndroidKey \
  --dart-define=AMAP_IOS_KEY=你的iOSKey
```

Key 不想进 shell 历史，可以建一个 **不提交** 的 `amap_keys.json`（记得加进 `.gitignore`）：

```json
{ "AMAP_ANDROID_KEY": "xxx", "AMAP_IOS_KEY": "yyy" }
```

```bash
flutter run --dart-define-from-file=amap_keys.json
```

---

## 5. 排错对照表

| 现象 | 原因 | 处理 |
|---|---|---|
| 地图纯白/灰白，无任何底图 | Key 未配置 / SHA1 或包名不匹配 | 看 logcat 是否有 `INVALID_USER_SCODE`；核对 SHA1 + PackageName |
| 地图白屏但日志正常 | 没设合规声明 `privacyStatement` | 本工程已在 `AmapConfig.privacy` 设置，别删 |
| 编译报 `Namespace not specified` | AGP 8 + 老插件 | 见 2.3 |
| 车标偏移几百米 | 忘了 WGS84→GCJ02 | 本工程在 `MapViewProvider._append` 统一纠偏，别绕过它直接用遥测 lat/lng |
| 车标抖动/跳格 | 直接改 Marker 坐标没插值 | 本工程用 `VehicleMap` 的 600ms 缓动插值，别在外部重建 Marker |
| 拖动地图后一直跟着跳回来 | 相机跟随没被暂停 | 本工程用「相机中心离车 > 25m」判定拖动，立即 `pauseFollowing()` |
| 定位权限弹不出来 | Android 未声明权限 / 用户选过"不再询问" | 检查 Manifest；已永久拒绝时只能引导去系统设置（本工程已处理） |

---

## 6. 合规提醒（上架前必看）

1. `AMapPrivacyStatement(hasContains/hasShow/hasAgree)` 三个值现在都写死为 `true`，
   正式发布前必须改成真实的隐私弹窗流程：用户点"同意"后再置 `hasAgree = true`。
2. 高德要求 App 内对外**透出审图号**，本工程已调用 `getMapContentApprovalNumber()`
   并显示在信息浮层底部（拿不到就不显示）。
3. `ws://` 是明文传输，Android 9+ 默认禁止，接真机时还需要
   `android:usesCleartextTraffic="true"`（这条在接 WebSocket 那轮就该加了）。
