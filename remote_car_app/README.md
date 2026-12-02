# 遥控车控制 App（Flutter · ESP32 · WebSocket · 高德地图）

Flutter 遥控车控制端。**同一套 UI 支持两种数据源**：本地 Mock（无硬件也能跑）和真实 ESP32（WebSocket），
在地图页一键切换。已实现：连接状态机、指数退避重连、3 秒信号丢失检测、IP/端口持久化、
高德地图实时定位（WGS84→GCJ02 纠偏）、Marker 平滑动画、相机跟随与「回到车辆」、5 分钟轨迹。

- 技术栈：Flutter 3.10+（用到 Dart 3 的 switch 表达式 / 增强枚举 / 记录类型）+ Provider
- 依赖：`web_socket_channel`（WS）、`shared_preferences`（设置）、`amap_flutter_map`（地图）、`permission_handler`（定位权限）
- 平台：Android 优先，iOS 兼容（地图在 iOS 上有已知 pod 风险，见 `docs/amap_setup.md` 第 3.3 节）
- 分层原则：**WebSocket 收发只在 Repository 层、地图 SDK 只在 `VehicleMap`**，Provider 与 UI 不碰 channel / 地图 API

---

## 1. 运行

### 只想拿到能装的 APK、不想装 Flutter？

把工程推到 GitHub，让云端编译成 `.apk` —— 全程不用装 Flutter / JDK / Android SDK，
一次约 5~10 分钟，产物在 Actions 页面的 Artifacts 里下载。
四步操作见 **[`docs/build_apk.md`](docs/build_apk.md)**。

### 本机开发

```bash
cd D:/workwuddy/app/remote_car_app
bash scripts/prepare_android.sh          # 首次：生成 android/ 壳并打补丁
flutter pub get
flutter run --dart-define=AMAP_ANDROID_KEY=你的高德Key
```

**高德 Key 是硬依赖**：没配就白屏（地图 SDK 的合规要求）。申请与控制台配置、AGP 8 报错修复、
iOS pod 处理、排错对照表，全在 **[`docs/amap_setup.md`](docs/amap_setup.md)**，大约 10 分钟配完。

平台壳目录（`android/`）被 `.gitignore` 排除，首次运行前先生成并打补丁（脚本幂等，可重复执行）：

```bash
cd D:/workwuddy/app/remote_car_app
bash scripts/prepare_android.sh
```

它做三件事：在**临时目录** `flutter create` 出 `android/` 再整体拷入（**不会覆盖 `lib/` 和 `pubspec.yaml`**）
→ 打补丁（5 条权限、`usesCleartextTraffic`、minSdk 23、compileSdk 34、AGP 降级到 7.4.2、旧插件 namespace）→ 自检并打印结果。

跑单元测试（坐标转换）：

```bash
flutter test
```

启动默认是**模拟模式**（上次用的模式会被记住）。切到真实模式后才发起 WebSocket 连接。

---

## 2. 目录结构

```
lib/
├── main.dart                              启动：先 await 读取本地设置，再 runApp
├── app.dart                               装配 Settings / Connection / Telemetry / MapView / Control 五个 Provider
│
├── core/
│   ├── config/app_config.dart             常量：默认地址、端口、超时、3s 信号判定、退避上限、Mock 起点
│   ├── config/amap_config.dart            ★ 高德 Key（--dart-define）、合规声明、缩放/阈值参数
│   ├── theme/app_theme.dart               暗色主题
│   ├── utils/coord_transform.dart         ★ WGS84 ⇄ GCJ02 + 球面距离（纯 Dart，零依赖，可单测）
│   └── services/location_permission_service.dart  ★ 定位权限申请（permission_handler）
│
├── data/                                  ★ 所有网络代码都在这层，UI 无法触及
│   ├── models/  connection_state / telemetry / vehicle_command
│   ├── services/ ws_service（传输层）、connection_manager（门面）
│   └── repositories/ telemetry_repository、command_sender（接口）
│                     mock_telemetry、mock_command（模拟实现）
│                     ws_telemetry、ws_command（真实实现）
│
└── features/
    ├── home/home_shell.dart               两 Tab + 顶部状态胶囊 + 设置入口
    ├── map/
    │   ├── map_page.dart                  地图页：数据源开关 + Key 提示 + 地图 + 页脚 + 权限提示
    │   ├── map_view_provider.dart         ★ 车辆 GCJ02 位置 / 5 分钟轨迹 / 跟随开关（唯一状态源）
    │   ├── models/track_point.dart        轨迹点（已是 GCJ02）
    │   └── widgets/
    │       ├── vehicle_map.dart           ★ 高德地图：Marker 插值动画、相机跟随、轨迹线、回中按钮
    │       ├── vehicle_marker_icon.dart   ★ Canvas 画箭头图标 → PNG → BitmapDescriptor
    │       ├── map_info_overlay.dart      车速 / 朝向 / 电量浮层 + 审图号
    │       └── mode_switch.dart           模拟 / 真实 分段开关
    ├── control/  control_page + control_provider + 5 个组件（方向键/滑块/状态条/反馈条/连接指示）
    ├── telemetry/telemetry_provider.dart  跟着 ConnectionManager 自动换源订阅
    └── settings/ settings_provider（IP/端口/模式持久化）+ settings_page

test/
└── core/utils/coord_transform_test.dart   ★ 坐标转换单测（参考值来自独立 Python 实现）

scripts/                                   ★ 无 Flutter 环境也能出包
├── prepare_android.sh                     生成 android/ 壳（临时目录生成后拷入，不动 lib/）+ 打补丁 + 自检
└── patch_android.py                       补丁：5 条权限、明文流量、minSdk/compileSdk、AGP 降级、旧插件 namespace、Key 占位符

.github/workflows/build-apk.yml            ★ 推送到 GitHub 即自动编译出 APK（详见 docs/build_apk.md）

docs/
├── amap_setup.md                          高德 Key 申请、原生配置、AGP 8 / iOS pod 排错
└── build_apk.md                           ★ 不用装 Flutter，四步拿到可安装的 APK
```

---

## 3. 地图（本轮新增，重点）

### 3.1 为什么必须纠偏

ESP32 的 GPS 输出 **WGS84**，高德用 **GCJ02**。直接上图位置会偏 300~600 米：

| 地点 | 偏移距离 |
|---|---|
| 上海人民广场 | 481 m |
| 北京天安门 | 555 m |
| 深圳市民中心 | 606 m |
| 乌鲁木齐 | 265 m |

纠偏只发生在**一个地方**：`MapViewProvider._append()` 里调 `CoordTransform.wgs84ToGcj02()`。
存进 `_track` 和 `_vehicle` 的已经是 GCJ02。所以：

- 想显示原始 WGS84 → 读 `Telemetry.lat/lng`（未纠偏）
- 想画到地图上 → 读 `MapViewProvider.vehicle`（已纠偏）

⚠️ 千万别在 UI 里拿 `Telemetry.lat/lng` 直接喂地图，否则就是上面那张表里的偏移。

`CoordTransform` 还提供 `gcj02ToWgs84`（迭代反解，往返误差 < 1e-8 度）和 `distanceMeters`（Haversine）。
单元测试用一份**独立的 Python 实现**离线算出 4 个城市的期望值来断言，不是拿被测代码自己抄回去，
所以公式常数写错会被测出来。

### 3.2 Marker 平滑移动怎么做的

遥测 500ms 一帧，直接改坐标是"跳格"。做法：

1. 新帧到达 → 记录 `(from=当前显示位置, to=新位置)`，起一个 600ms 的缓动
2. Ticker 里按 `easeOutCubic` 插值，**25fps** 刷新（40ms 节流，避免每帧都走 platform channel）
3. Marker 用 `copyWith(positionParam:, rotationParam:, iconParam:)` 更新 —— **保住 id**，
   原生侧执行的是"移动"而不是"删掉重加"（后者会闪）
4. 朝向也用角度插值：359° → 1° 走 2°，不会倒转 358°

### 3.3 跟随 / 暂停跟随

- 跟随时：每帧遥测把相机 `moveCamera(animated, 500ms)` 拉到车上
- **用户拖动 → 暂停**：插件没有"移动来源"参数，所以用两重判据
  ① 主动 `moveCamera` 后 900ms 内的回调忽略；② 相机中心离车 > **25m** 才认定被拖走
- 暂停后右下角出现 **「回到车辆」** 胶囊按钮，点击 → 恢复跟随 + 相机拉回并放大到 17.5

> 一个坑我特意避开了：跟随状态下每 500ms 都会移动相机，如果每次都重置抑制窗口，
> 用户拖动就永远检测不到。所以抑制窗口**只在跨 80m 以上的大跳转**（首次定位、换场地）时才开，
> 正常跟随靠距离判据即可。

缩放不会清除跟随（缩放不改变中心点），倾斜/旋转手势被关掉（歪图在遥控场景里反而误导）。

### 3.4 轨迹（最近 5 分钟）

- `MapViewProvider` 用**到达时间**做滑窗裁剪，窗口默认 5 分钟（500ms × 600 点）
- 断流时也有一个 10s 定时器在裁剪，否则信号一丢，窗口就冻住了
- 折线复用同一个 `Polyline` 实例（`copyWith(pointsParam:)`），同样避免每帧重建
- 切模拟/真实时用 `TelemetryProvider.sourceGeneration` 判断换源，**旧轨迹整条清掉**，
  否则会把上海的模拟点和真机点连成一条穿越中国的线

### 3.5 实时浮层

地图顶部一条窄带：**车速**（m/s + km/h）、**朝向**（度数 + 八方位中文，箭头随朝向旋转）、
**电量**（百分比 + 进度条，≤50% 黄、≤20% 红），底部小字是轨迹点数和**高德审图号**（合规要求）。

### 3.6 定位权限

`ACCESS_FINE_LOCATION` + `ACCESS_COARSE_LOCATION` 已在 `docs/amap_setup.md` 给出 Manifest 片段；
iOS 需要 `NSLocationWhenInUseUsageDescription`。运行时在进入地图页首帧后申请一次。

**重点**：车辆位置来自遥测，**不依赖手机 GPS**。所以用户拒绝定位权限时，地图和车辆 Marker 照常工作，
只是"我的位置"不可用 —— 页脚会显示一条提示，永久拒绝时给「去设置」入口，不会反复骚扰。

---

## 4. 数据协议（字段名/类型/单位不可改）

```json
// 下行（车 → App）
{"type":"telemetry","ts":1733100000000,
 "payload":{"lat":31.230416,"lng":121.473701,"speed":1.24,"heading":87.5,"battery":96,"rssi":-62}}

// 上行（App → 车）
{"type":"cmd","seq":3,"ts":1733100000500,
 "payload":{"action":"move","dir":"forward","speed":40}}
```

| 字段 | 类型 | 单位/取值 |
| --- | --- | --- |
| `ts` | int | 毫秒时间戳 |
| `lat` / `lng` | double | **WGS84 原始值**，不纠偏（纠偏在 App 显示层做） |
| `speed` | double | m/s（硬件上报的实际速度，≠ 滑块设定值） |
| `heading` | double | 度，0~360，正北为 0 |
| `battery` | int | 0~100 |
| `rssi` | int | dBm |
| `dir` | string | forward / backward / left / right / stop |
| `speed`（指令） | int | 0~100 百分比 |

`seq` 只在**发送成功后**自增，保证硬件侧看到的序号连续、可用于判断丢包。

---

## 5. 连接状态机与重连

四态：`disconnected` / `connecting` / `connected` / `error`，控制页顶部**颜色圆点 + 文字**：
绿=已连接、黄=连接中、红=异常/重连中、灰=未连接。

- **指数退避**：1s → 2s → 4s → 8s → 16s → 30s（封顶 30s），连上即归零；可点「立即重试」跳过等待
- **重连期间按钮置灰**：`ControlProvider.canSend` 只在 `connected` 时为真
- **信号丢失（3 秒）**：与状态机解耦的独立标记 —— 连接还在但没数据；收到帧自动恢复，
  断线时清零避免和「连接异常」双提示

---

## 6. 与 ESP32 联调

1. 手机连上车的 WiFi（车做 AP 时看固件 `AP_SSID`；用路由器则同一局域网）
2. App 右上角齿轮 → 填 IP 与端口（默认 `192.168.4.1:81`）→ 保存（本地持久化，重启不丢）
3. 地图页右上「真实」→ 状态变「连接中」→「已连接」
4. 控制页点方向键，控制台出现 `[TX][WS] {"type":"cmd",...}`，车应动作；同时 500ms 一帧遥测

排障顺序：状态条「连接异常」→ 查地址/端口/防火墙/明文流量配置；
`connected + 信号丢失` → 链路通但固件没推遥测（查 GPS 接线、`type` 字段、500ms 定时器）；
**地图白屏** → 查高德 Key（见 `docs/amap_setup.md` 排错表）；**车标偏移几百米** → 确认你用的是 `MapViewProvider.vehicle` 而不是 `Telemetry.lat/lng`。

### 平台配置（接真机必需）

Android（`android/app/src/main/AndroidManifest.xml`）：

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<!-- <application> 标签上加：ws:// 是明文流量，Android 9+ 默认禁止 -->
<application android:usesCleartextTraffic="true" ... >
```

iOS（`ios/Runner/Info.plist`）：

```xml
<key>NSAppTransportSecurity</key>
<dict><key>NSAllowsLocalNetworking</key><true/></dict>
<key>NSLocalNetworkUsageDescription</key>
<string>需要访问局域网内的遥控车设备</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>需要定位权限以在地图上显示你的位置</string>
```

---

## 7. 已知限制 / 下一步

1. **代码未经编译验证**（本机无 Flutter/Dart SDK）。已做：括号配对、相对 import 存在性、
   残留引用、以及**逐个核对高德插件 3.0.0 的 API 签名**（`AMapWidget` 参数、`Marker.copyWith`、
   `Polyline` 无 `zIndex` 构造参数、`BitmapDescriptor.fromBytes`、`CameraUpdate` 工厂方法）。
   你 `flutter pub get` 后如有报错，把原文发我直接改。
2. **固件 2 秒安全停车 vs App 点按发送**：当前每点一次发一条，车最多动 2 秒就停。
   建议 App 侧改成「按住方向键每 300~500ms 重发同向指令」+「松手发 stop」，别放宽固件超时。
3. **轨迹只在内存里**，没落盘；App 重启即清空。需要复盘跑线可以加 SQLite/文件导出 GPX。
4. **`amap_flutter_map` 停更于 2021-11**（3.0.0）。Android 可正常用（加 namespace 补丁）；
   iOS 的 `AMap3DMap` pod 版本偏旧，新 Xcode 上可能要在 Podfile 里手动升版本。
5. 未做指令应答（ACK）与超时重发；需要可靠控制建议固件对每条 `seq` 回 `{"type":"ack","seq":N}`。
