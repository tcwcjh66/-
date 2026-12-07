#!/bin/bash
# 只拍 3.79 记忆页，给界面验收用；不跑 58 张主题矩阵。
set -euo pipefail

DEVICE=$(xcrun simctl list devices available | awk -F'[()]' '/iPhone/ {print $2; exit}')
if [ -z "${DEVICE:-}" ]; then
  echo "::warning::没有可用 iPhone 模拟器"
  exit 1
fi
echo "simulator udid: $DEVICE"

xcodebuild -project TianCaiWei.xcodeproj \
  -scheme TianCaiWei \
  -sdk iphonesimulator \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$DEVICE" \
  -derivedDataPath out-sim \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build 2>&1 | tee sim-build.log | tail -30

APP="out-sim/Build/Products/Debug-iphonesimulator/TianCaiWei.app"
[ -d "$APP" ] || APP=$(find out-sim -type d -name 'TianCaiWei.app' | head -1)
[ -d "$APP" ] || { echo "::warning::模拟器产物没找到"; exit 1; }

xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl install "$DEVICE" "$APP"
mkdir -p screenshots

xcrun simctl launch "$DEVICE" com.tiancaiwei.app -twSkipOnboarding >/dev/null || true
sleep 18
xcrun simctl terminate "$DEVICE" com.tiancaiwei.app 2>/dev/null || true
sleep 1

shoot() {
  local out="$1"; shift
  xcrun simctl terminate "$DEVICE" com.tiancaiwei.app 2>/dev/null || true
  sleep 1
  xcrun simctl launch "$DEVICE" com.tiancaiwei.app -twSkipOnboarding -twSkipNotifyPrompt "$@" >/dev/null
  sleep 9
  xcrun simctl io "$DEVICE" screenshot "$out" 2>/dev/null || true
  local size
  size=$(stat -f%z "$out" 2>/dev/null || echo 0)
  echo "$out $size bytes"
}

shoot screenshots/23-memory-today.png -twTab memory
shoot screenshots/24-memory-record.png -twTab memory -twMemoryTab record
shoot screenshots/25-memory-review.png -twTab memory -twMemoryTab review
shoot screenshots/26-memory-detail.png -twTab memory -twOpenMemoryDetail
shoot screenshots/27-memory-settings.png -twTab memory -twOpenMemorySettings
shoot screenshots/28-memory-faces.png -twTab memory -twOpenMemoryFaces
ls -lh screenshots
