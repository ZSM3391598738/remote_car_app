#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
对 `flutter create --platforms=android` 生成的 android/ 壳做工程级补丁。

为什么需要这个脚本（而不是把配置直接写在 workflow 里）：
  amap_flutter_map 最后发布于 2021-11，它的 android/build.gradle 用的是
  AGP 7 时代的老写法（compileSdkVersion xxx 这类方法调用），在 AGP 8 下会直接
  报 "Could not find method compileSdkVersion()"。所以这里把 AGP 降到 7.4.2，
  这是唯一能同时满足「高德旧插件」和「permission_handler 11.x」的组合。

幂等：所有替换都先判断是否已生效，重复执行不会叠加或报错。
用法：python3 scripts/patch_android.py <项目根目录>
"""

from __future__ import annotations

import os
import re
import sys

# ─────────────────────────── 配置项 ───────────────────────────

# 降级目标：AGP 7.4.2 + Gradle 7.6.1（兼容 2021 年插件，支持 Java 17）
AGP_VERSION = "7.4.2"
GRADLE_VERSION = "7.6.1"

# 最低 SDK：高德地图 21+，permission_handler 21+，取 23 留余量
MIN_SDK = 23
COMPILE_SDK = 34

# 需要声明的权限：网络（WebSocket）+ 定位（地图/权限申请）+ WiFi 状态（信号强度）
PERMISSIONS = [
    "android.permission.INTERNET",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.ACCESS_WIFI_STATE",
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
]

# 高德 Key 占位符，真实值由 CI 通过环境变量 AMAP_ANDROID_KEY 注入
AMAP_PLACEHOLDER = "AMAP_KEY"

_log: list[str] = []


def log(msg: str) -> None:
    _log.append(msg)
    print(msg)


def read(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def write(path: str, content: str) -> None:
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(content)


# ─────────────────────── 1. AndroidManifest.xml ───────────────────────


def patch_manifest(root: str) -> None:
    path = os.path.join(root, "android", "app", "src", "main", "AndroidManifest.xml")
    if not os.path.exists(path):
        log("  ! 找不到 AndroidManifest.xml，跳过")
        return

    src = read(path)
    changed = False

    # 1.1 权限声明：插在 <manifest ...> 之后、<application 之前
    missing = [p for p in PERMISSIONS if f'android:name="{p}"' not in src]
    if missing:
        block = "\n".join(
            f'    <uses-permission android:name="{p}" />' for p in missing
        )
        m = re.search(r"<manifest\b[^>]*>", src)
        if m:
            src = src[: m.end()] + "\n" + block + src[m.end() :]
            changed = True
            log(f"  + 加入 {len(missing)} 条权限声明")

    # 1.2 明文流量：ws:// 是明文，Android 9+ 默认拦截，必须显式放开
    if "usesCleartextTraffic" not in src:
        src = re.sub(
            r"(<application\b)",
            r'\1\n        android:usesCleartextTraffic="true"',
            src,
            count=1,
        )
        changed = True
        log("  + 开启 usesCleartextTraffic（允许 ws:// 明文）")

    # 1.3 高德 Key：走 manifestPlaceholders 注入，源码里不出现真实 Key
    if "com.amap.api.v2.apikey" not in src:
        meta = (
            f'\n        <meta-data\n'
            f'            android:name="com.amap.api.v2.apikey"\n'
            f'            android:value="${{{AMAP_PLACEHOLDER}}}" />'
        )
        # 连同 </application> 前的换行与缩进一起替换，避免留下只有空白的空行
        src = re.sub(
            r"\n([ \t]*)</application>",
            meta + r"\n\1</application>",
            src,
            count=1,
        )
        changed = True
        log("  + 加入高德 Key 占位符（由 CI Secret 注入）")

    if changed:
        write(path, src)
    else:
        log("  = AndroidManifest.xml 已是目标状态")


# ─────────────────────── 2. android/app/build.gradle ───────────────────────


def patch_app_gradle(root: str) -> None:
    path = os.path.join(root, "android", "app", "build.gradle")
    if not os.path.exists(path):
        log("  ! 找不到 app/build.gradle，跳过")
        return

    src = read(path)
    orig = src

    # 2.1 minSdk：模板给的是 flutter.minSdkVersion（旧的 21），这里显式抬到 23
    src = re.sub(
        r"minSdk\s*=\s*flutter\.minSdkVersion",
        f"minSdk = {MIN_SDK}",
        src,
    )
    src = re.sub(
        r"minSdkVersion\s+flutter\.minSdkVersion",
        f"minSdkVersion {MIN_SDK}",
        src,
    )

    # 2.2 compileSdk：permission_handler 11.x 需要 33+，显式写 34
    src = re.sub(
        r"compileSdk\s*=\s*flutter\.compileSdkVersion",
        f"compileSdk = {COMPILE_SDK}",
        src,
    )
    src = re.sub(
        r"compileSdkVersion\s+flutter\.compileSdkVersion",
        f"compileSdkVersion {COMPILE_SDK}",
        src,
    )

    # 2.3 注入高德 Key 占位符
    if "manifestPlaceholders" not in src and "defaultConfig {" in src:
        src = src.replace(
            "defaultConfig {",
            "defaultConfig {\n"
            f'        manifestPlaceholders = [{AMAP_PLACEHOLDER}: '
            f'(System.getenv("AMAP_ANDROID_KEY") ?: "")]',
            1,
        )

    if src != orig:
        write(path, src)
        log(f"  + app/build.gradle：minSdk={MIN_SDK}, compileSdk={COMPILE_SDK}, 注入 AMAP_KEY")
    else:
        log("  = app/build.gradle 已是目标状态")


# ─────────────────────── 3. AGP / Gradle 降级 ───────────────────────


def patch_toolchain(root: str) -> None:
    # 3.1 settings.gradle 里的 AGP 版本
    settings = os.path.join(root, "android", "settings.gradle")
    if os.path.exists(settings):
        src = read(settings)
        new = re.sub(
            r'(id\s+"com\.android\.application"\s+version\s+")[\d.]+(")',
            rf"\g<1>{AGP_VERSION}\g<2>",
            src,
        )
        new = re.sub(
            r"(id\s+'com\.android\.application'\s+version\s+')[\d.]+(')",
            rf"\g<1>{AGP_VERSION}\g<2>",
            new,
        )
        if new != src:
            write(settings, new)
            log(f"  + AGP 降级到 {AGP_VERSION}（兼容 amap_flutter_map）")
        else:
            log("  = settings.gradle 已处理")
    else:
        log("  ! 找不到 settings.gradle")

    # 3.2 Gradle wrapper 版本
    wrapper = os.path.join(root, "android", "gradle", "wrapper", "gradle-wrapper.properties")
    if os.path.exists(wrapper):
        src = read(wrapper)
        new = re.sub(
            r"gradle-[\d.]+-(all|bin)\.zip",
            f"gradle-{GRADLE_VERSION}-all.zip",
            src,
        )
        if new != src:
            write(wrapper, new)
            log(f"  + Gradle 固定为 {GRADLE_VERSION}")
        else:
            log("  = gradle-wrapper 已处理")
    else:
        log("  ! 找不到 gradle-wrapper.properties")


# ────────────────── 4. 根 build.gradle：旧插件兜底补丁 ──────────────────

_ROOT_PATCH_MARK = "// [patch_android.py] 旧插件兼容补丁"

_ROOT_PATCH = f"""
{_ROOT_PATCH_MARK}
// 作用：为 2021 年前后的插件（如 amap_flutter_map、permission_handler）补齐
// AGP 7.4+ 需要的 namespace，并从 AndroidManifest 的 package 属性推导。
subprojects {{ subproject ->
    subproject.afterEvaluate {{
        def androidExt = subproject.extensions.findByName('android')
        if (androidExt == null) return

        // 4.1 namespace 兜底
        try {{
            def ns = androidExt.namespace
            if (ns == null || ns.toString().trim().isEmpty()) {{
                def manifestFile = new File(subproject.projectDir, 'src/main/AndroidManifest.xml')
                if (manifestFile.exists()) {{
                    def pkg = new groovy.xml.XmlParser(false, false).parse(manifestFile).@package
                    if (pkg) {{
                        androidExt.namespace = pkg.toString()
                        logger.lifecycle("[patch] namespace 补齐: ${{subproject.name}} -> ${{pkg}}")
                    }}
                }}
            }}
        }} catch (Throwable ignored) {{ }}

        // 4.2 compileSdk 兜底：旧插件常锁在 26/28，和 flutter 依赖链冲突
        try {{
            if (androidExt.compileSdkVersion == null) {{
                androidExt.compileSdkVersion({COMPILE_SDK})
            }}
        }} catch (Throwable ignored) {{ }}
    }}
}}
"""


def patch_root_gradle(root: str) -> None:
    path = os.path.join(root, "android", "build.gradle")
    if not os.path.exists(path):
        log("  ! 找不到根 build.gradle，跳过")
        return

    src = read(path)
    if _ROOT_PATCH_MARK in src:
        log("  = 根 build.gradle 已有兼容补丁")
        return

    write(path, src.rstrip() + "\n" + _ROOT_PATCH)
    log("  + 根 build.gradle 追加插件兼容补丁（namespace / compileSdk 兜底）")


# ─────────────────────────── 主流程 ───────────────────────────


def main() -> int:
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    root = os.path.abspath(root)

    if not os.path.isdir(os.path.join(root, "android")):
        print(f"错误：{root} 下没有 android/ 目录，请先执行 flutter create")
        return 1

    print("=== 开始修补 android 壳 ===")
    patch_manifest(root)
    patch_app_gradle(root)
    patch_toolchain(root)
    # patch_root_gradle(root)
    print("=== 修补完成 ===")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
