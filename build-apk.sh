#!/usr/bin/env bash
# 不依赖 Gradle 的 APK 构建脚本
#
# 依赖：
#   - JDK 17+
#   - Android SDK: build-tools (aapt2/zipalign/apksigner) + platforms/android-34
#
# 用法：
#   export ANDROID_HOME=/path/to/sdk
#   export KS_PATH=/path/to/your.jks KS_PASS=xxx KEY_ALIAS=xxx KEY_PASS=xxx
#   ./build-apk.sh
#
# 注意（arm64 机器）：
#   Google 的 aapt2/zipalign 只有 x86_64 版本。若在 aarch64 上构建，需要
#   qemu-user-static 与 amd64 运行时库，并把二进制包装成：
#     #!/bin/bash
#     exec /usr/bin/qemu-x86_64-static /path/to/aapt2.real "$@"
#   d8 / apksigner 是 Java 程序，与架构无关。

set -euo pipefail

ANDROID_HOME="${ANDROID_HOME:?请设置 ANDROID_HOME}"
BUILD_TOOLS="${BUILD_TOOLS:-$ANDROID_HOME/build-tools/34.0.0}"
PLATFORM="${PLATFORM:-$ANDROID_HOME/platforms/android-34/android.jar}"

: "${KS_PATH:?请设置 KS_PATH（签名密钥路径）}"
: "${KS_PASS:?请设置 KS_PASS}"
: "${KEY_ALIAS:?请设置 KEY_ALIAS}"
: "${KEY_PASS:?请设置 KEY_PASS}"

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/app/src/main"
OUT="$ROOT/build"

rm -rf "$OUT"
mkdir -p "$OUT/res" "$OUT/gen" "$OUT/classes" "$OUT/dex"

echo "==> 1/6 编译资源"
"$BUILD_TOOLS/aapt2" compile --dir "$APP/res" -o "$OUT/res.zip"

echo "==> 2/6 链接资源"
"$BUILD_TOOLS/aapt2" link \
  -o "$OUT/base.apk" \
  -I "$PLATFORM" \
  --manifest "$APP/AndroidManifest.xml" \
  -A "$APP/assets" \
  --java "$OUT/gen" \
  --min-sdk-version 24 --target-sdk-version 34 \
  "$OUT/res.zip"

echo "==> 3/6 编译 Java"
javac -source 8 -target 8 \
  -bootclasspath "$PLATFORM" -classpath "$PLATFORM" \
  -d "$OUT/classes" \
  $(find "$APP/java" "$OUT/gen" -name "*.java")

echo "==> 4/6 转 dex"
D8_JAR="$BUILD_TOOLS/lib/d8.jar"
java -cp "$D8_JAR" com.android.tools.r8.D8 \
  --min-api 24 --output "$OUT/dex" \
  $(find "$OUT/classes" -name "*.class")

echo "==> 5/6 打包 + 对齐"
cp "$OUT/base.apk" "$OUT/unsigned.apk"
(cd "$OUT" && zip -q -j unsigned.apk dex/classes.dex)
"$BUILD_TOOLS/zipalign" -f -p 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"

echo "==> 6/6 签名"
java -jar "$BUILD_TOOLS/lib/apksigner.jar" sign \
  --ks "$KS_PATH" --ks-pass "pass:$KS_PASS" \
  --ks-key-alias "$KEY_ALIAS" --key-pass "pass:$KEY_PASS" \
  --min-sdk-version 24 --v1-signing-enabled true --v2-signing-enabled true \
  --out "$OUT/calorie-tracker.apk" "$OUT/aligned.apk"

echo
echo "完成: $OUT/calorie-tracker.apk"
java -jar "$BUILD_TOOLS/lib/apksigner.jar" verify --min-sdk-version 24 "$OUT/calorie-tracker.apk" \
  && echo "签名校验通过"
