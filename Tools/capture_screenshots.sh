#!/bin/bash
# 在 GitHub macOS runner 的模拟器里跑一遍动作库三屏，产出可验收的截图。
# 这里不碰真机，也不涉及签名；失败只影响截图工件，不影响 ipa。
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
  build 2>&1 | tee sim-build.log | tail -40

APP="out-sim/Build/Products/Debug-iphonesimulator/TianCaiWei.app"
if [ ! -d "$APP" ]; then
  APP=$(find out-sim -type d -name 'TianCaiWei.app' | head -1)
fi
if [ -z "${APP:-}" ]; then
  echo "::warning::模拟器构建产物没找到"
  exit 1
fi
echo "app: $APP"

xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl install "$DEVICE" "$APP"

# 跳过引导，直接进入主界面；RootView 识别 -twSkipOnboarding
xcrun simctl launch "$DEVICE" com.tiancaiwei.app -twSkipOnboarding >/dev/null
sleep 4

# 状态栏统一成 9:41，截图看起来像成品而不是随机时间
xcrun simctl status_bar "$DEVICE" override \
  --time "9:41" --batteryState charged --batteryLevel 100 \
  --wifiBars 3 --cellularBars 4 2>/dev/null || true

mkdir -p screenshots
xcrun simctl io "$DEVICE" screenshot screenshots/01-home.png

xcrun simctl openurl "$DEVICE" 'twfit://lib'
sleep 3
xcrun simctl io "$DEVICE" screenshot screenshots/02-library.png

MOVE=$(python3 - <<'PY'
from urllib.parse import quote
print(quote('杠铃深蹲'))
PY
)
xcrun simctl openurl "$DEVICE" "twfit://lib?move=$MOVE"
sleep 3
xcrun simctl io "$DEVICE" screenshot screenshots/03-move-detail.png

ls -lh screenshots
