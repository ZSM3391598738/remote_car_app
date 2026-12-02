#!/usr/bin/env bash
# ============================================================================
# 为 remote_car_app 生成（或修补）android/ 原生壳。
#
# 本工程刻意不提交 android/ 目录 —— 它由 `flutter create` 按当前 Flutter
# 版本生成，写死一份模板反而容易随 SDK 升级腐坏。这个脚本的作用是：
#
#   1. 没有 android/ 就先在临时目录生成，再整体拷进来
#      （不在工程根目录直接执行 flutter create，避免覆盖 lib/ 与 pubspec.yaml）
#   2. 调用 patch_android.py 打补丁：权限 / 明文流量 / 高德 Key /
#      minSdk / compileSdk / AGP 与 Gradle 版本 / 旧插件 namespace 兼容
#
# 幂等：重复执行安全，本地和 GitHub Actions 走的是同一套逻辑。
#
# 用法：
#   bash scripts/prepare_android.sh
#   AMAP_ANDROID_KEY=你的高德Key bash scripts/prepare_android.sh
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
ANDROID_DIR="$PROJECT_DIR/android"

# 与 pubspec.yaml 的 name 保持一致，否则 applicationId / 包路径会对不上
PROJECT_NAME="remote_car_app"
ORG="com.example"

# python 解释器：CI 里是 python3，Windows Git Bash 里可能只有 python
if command -v python3 >/dev/null 2>&1; then
  PY=python3
elif command -v python >/dev/null 2>&1; then
  PY=python
else
  echo "错误：找不到 python，无法执行补丁脚本" >&2
  exit 1
fi

cd "$PROJECT_DIR"

# ── 第 1 步：按需生成 android 壳 ──────────────────────────────────────────
if [ -d "$ANDROID_DIR" ]; then
  echo "==> 已存在 android/ 目录，跳过生成，直接修补"
else
  echo "==> 生成 android/ 壳（临时目录生成后拷入，不影响 lib/）"
  TMP_SHELL="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '$TMP_SHELL'" EXIT

  flutter create \
    --platforms=android \
    --org "$ORG" \
    --project-name "$PROJECT_NAME" \
    --no-pub \
    "$TMP_SHELL" >/dev/null

  cp -r "$TMP_SHELL/android" "$ANDROID_DIR"
  echo "    已拷入 android/（模板版本：$(grep -o 'gradle-[0-9.]*-all.zip' "$ANDROID_DIR/gradle/wrapper/gradle-wrapper.properties" || echo '未知')）"
fi

# ── 第 2 步：打补丁 ─────────────────────────────────────────────────────
"$PY" "$SCRIPT_DIR/patch_android.py" "$PROJECT_DIR"

# ── 第 3 步：自检 ───────────────────────────────────────────────────────
echo "==> 自检"
MANIFEST="$ANDROID_DIR/app/src/main/AndroidManifest.xml"
for perm in INTERNET ACCESS_FINE_LOCATION; do
  if grep -q "android.permission.$perm" "$MANIFEST"; then
    echo "    ✓ $perm"
  else
    echo "    ✗ $perm 缺失" >&2
    exit 1
  fi
done
grep -q 'usesCleartextTraffic' "$MANIFEST" && echo "    ✓ 明文流量已放开（ws:// 可用）"
grep -q 'com.amap.api.v2.apikey' "$MANIFEST" && echo "    ✓ 高德 Key 占位符已就位"

if [ -n "${AMAP_ANDROID_KEY:-}" ]; then
  echo "    ✓ AMAP_ANDROID_KEY 已传入（构建时注入，不写进源码）"
else
  echo "    ! 未提供 AMAP_ANDROID_KEY —— APK 能装能跑，但地图页会白屏"
fi

echo "==> 准备完成：$ANDROID_DIR"
