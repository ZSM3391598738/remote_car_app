# 云端构建 APK（不用装 Flutter）

这份文档解决的问题：**你手上只有一份 Dart 源码，怎么拿到能装进手机的 `.apk`。**

结论是交给 GitHub 的服务器编译。你不需要在本机装 Flutter、JDK、Android SDK 中的任何一个。

---

## 1. 你需要准备什么

| 项 | 说明 |
|---|---|
| GitHub 账号 | 免费账号即可；public 仓库 Actions 完全免费，private 仓库每月 2000 分钟（本项目一次构建约 5~10 分钟） |
| 一个手机 | Android 7.0（API 24）及以上 |
| 高德 Android Key | **可选**。不配也能出包，只是地图页白屏，其它页面正常。申请见 `docs/amap_setup.md` |

---

## 2. 四步出包

### 第 1 步：建仓库

在 GitHub 新建一个空仓库（不要勾选 README / .gitignore，避免和本地文件冲突），记下地址，例如
`https://github.com/你的用户名/remote_car_app.git`。

### 第 2 步：把工程推上去

在本工程根目录（`remote_car_app/`，也就是有 `pubspec.yaml` 的那一层）执行：

```bash
git init
git add .
git commit -m "feat: 遥控车控制 App（WebSocket + 高德地图）"
git branch -M main
git remote add origin https://github.com/你的用户名/remote_car_app.git
git push -u origin main
```

> `android/` 和 `ios/` 被 `.gitignore` 排除了，这是刻意的 —— 它们会在云端由脚本按 Flutter 版本生成，你推上去的只有 `lib/`、`test/`、`scripts/`、`.github/` 这些真正的源码。

### 第 3 步：（建议）配高德 Key

仓库页面 → **Settings** → 左侧 **Secrets and variables** → **Actions** → **New repository secret**

- Name：`AMAP_ANDROID_KEY`
- Secret：你申请到的 Android Key

跳过这步也能出包，但地图页会是一片空白。

> ⚠️ 高德 Key 绑定的是 **包名 + SHA1**。本项目的包名固定为 `com.example.remote_car_app`；
> 由于 CI 用 debug 签名，你还需要把这个 debug 证书的 SHA1 填进高德控制台（见本文第 5 节）。

### 第 4 步：等编译，下载 APK

推送完成后，仓库页面 → **Actions** 标签 → 点进最新的 `build-apk` 运行记录：

- 黄点在转 = 正在编译（首次约 8~12 分钟，主要耗在下载 Gradle 依赖）
- 绿勾 = 成功。页面底部 **Artifacts** 区域会出现 `remote-car-app-apk`，点击下载
- 红叉 = 失败。展开报错的 step，把最后 30 行日志发我，我直接改

下载得到的是 `remote-car-app-apk.zip`，解压后是 `remote-car-app-r<构建号>.apk`，传到手机点开安装。

> 手机若提示"未知来源应用"，在设置里允许你的文件管理器安装未知应用即可。

---

## 3. 装好之后怎么用

1. 打开 App 直接进**地图页**，顶部有一个 **模拟 / 真实** 开关 —— 默认是模拟模式，不需要任何硬件也能看到车标在地图上跑。
2. 点右上角齿轮进**设置页**，填 ESP32 的 IP 和端口（固件串口会打印，例如 `192.168.4.1` / `81`），保存。
3. 把地图页开关切到**真实**，控制页顶部圆点变绿即连上。
4. 连不上时看圆点旁的文字：`正在连接` / `第 N 次重连 · 约 X 秒后重试` / `连接异常`。断线会自动按 1s→2s→4s→…→30s 退避重连。

---

## 4. 脚本到底改了什么

`scripts/prepare_android.sh` 先跑 `flutter create --platforms=android` 生成壳（在临时目录生成后拷入，**不会覆盖 `lib/`**），
再由 `scripts/patch_android.py` 打补丁。补丁内容：

| 改动 | 为什么 |
|---|---|
| 加 5 条权限：INTERNET / ACCESS_NETWORK_STATE / ACCESS_WIFI_STATE / ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION | WebSocket 收数据需要网络；地图与权限申请需要定位 |
| `android:usesCleartextTraffic="true"` | `ws://` 是明文，Android 9+ 默认拦截，不加连不上 ESP32 |
| `minSdk = 23` | 高德地图与 permission_handler 都要求 21+，取 23 留余量 |
| `compileSdk = 34` | permission_handler 11.x 要求 33+ |
| **AGP 降到 7.4.2 + Gradle 降到 7.6.1** | `amap_flutter_map` 停更于 2021-11，`build.gradle` 用的是 AGP 7 的老写法，在 AGP 8 下报 `Could not find method compileSdkVersion()`。这是唯一能同时满足高德旧插件和 permission_handler 的组合 |
| 给所有老插件补 `namespace` | AGP 7.4+ 要求每个 module 声明 namespace，旧插件没有 |
| 插入高德 Key 占位符 `${AMAP_KEY}` | Key 通过 GitHub Secret 注入，源码里不出现真实 Key |

脚本是**幂等**的，重复执行不会叠加改动。已用仿真模板验证：XML 解析通过、补丁二次执行无变化。

Flutter 版本在 workflow 里**锁定 3.24.5**，因为补丁是按 Groovy DSL 的模板结构做的文本替换，新版 Flutter 已切到 Kotlin DSL（`build.gradle.kts`），会失配。要升级 Flutter，得先改 `patch_android.py`。

---

## 5. 高德 Key 的 SHA1 从哪来

高德 Key 绑定的是 **包名 + SHA1**，两个都得对上才出图。包名固定是 `com.example.remote_car_app`，
SHA1 用 debug 证书的指纹。

### 最省事的办法：从 CI 日志里抄

workflow 里有一个专门打印指纹的 step。第一次推送后：

1. 打开 Actions 里失败的（或成功的）那次运行，展开 **「生成 debug 签名并打印 SHA1」**
2. 日志里会有一段：

   ```
   ================ 复制下面这一行到高德控制台 ================
   SHA1: 3A:1F:...（40 位十六进制）
   包名：com.example.remote_car_app
   ==========================================================
   ```

3. 把这串 SHA1 和高德控制台里的 Key 对应起来，保存
4. 回到 Actions 点 **Re-run all jobs**（或随便提交一次），这次地图就有图了

> 这个 keystore 是 CI 每次新建的，指纹会在每次全新构建时变化。GitHub 的 runner 是无状态的，
> 如果发现每次 SHA1 都不一样，把第一次拿到的 SHA1 填进高德控制台后，仍可能因为换机器而失配 ——
> 那就需要固定签名（下一步工作）。当前阶段用一次性跑通验证即可。

### 或者在本机取

装过 Android 开发环境的机器上：

```bash
# macOS / Linux
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android

# Windows（Git Bash）
keytool -list -v -keystore "$USERPROFILE/.android/debug.keystore" -alias androiddebugkey -storepass android -keypass android
```

`keytool` 随 JDK 附带。输出里找 `SHA1:` 那一行。

> **真机长期使用建议固定签名**：把 `debug.keystore` 作为 base64 secret 传进 CI，
> 或建一个专用 keystore 配 `key.properties`。否则高德 Key 会因为 SHA1 变化反复失配。

---

## 6. 本地等价流程（可选）

想在本机出包，装好 Flutter 后这两条命令等价于云端做的事：

```bash
cd remote_car_app
bash scripts/prepare_android.sh          # 生成壳 + 打补丁
flutter pub get && flutter build apk --release
# 产物：build/app/outputs/flutter-apk/app-release.apk
```

Windows 下用 Git Bash 执行 `.sh`；没有 Git Bash 就手动 `flutter create --platforms=android --org com.example --project-name remote_car_app <临时目录>`，把 `android/` 拷进来，再 `python scripts/patch_android.py .`。

---

## 7. 出问题先看这里

| 现象 | 原因 | 处理 |
|---|---|---|
| Actions 里 `prepare_android.sh` 失败 | 模板结构与预期不符（通常是 Flutter 版本被改） | 确认 workflow 里 `flutter-version: "3.24.5"` 没被改 |
| 编译报 `Could not find method compileSdkVersion()` | AGP 没降到 7.4.2 | 检查 `android/settings.gradle` 里 `com.android.application` 的 version |
| 编译报 `Namespace not specified` | 兼容补丁没生效 | 检查 `android/build.gradle` 末尾是否有 `[patch_android.py]` 标记 |
| App 装上了但地图纯灰/纯白 | 高德 Key 没配或 SHA1 不匹配 | 回到第 3、5 节 |
| App 装上，真实模式连不上车 | 手机和 ESP32 不在同一网段，或 `ws://` 被拦 | 先确认手机连的是车开的 AP；权限里的 cleartext 已在补丁中处理 |
| 安装时提示"解析包错误" | 传输过程损坏，或 Android 版本低于 7.0 | 重新下载；确认系统版本 |
