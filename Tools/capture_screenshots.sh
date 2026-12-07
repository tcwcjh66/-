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

mkdir -p screenshots

# 第一次冷启动最慢：先跑一次首页并等它彻底落稳，再开始正式截图。
# 这台 Intel runner 上，冷启动 10 秒仍可能停在启动屏。
xcrun simctl launch "$DEVICE" com.tiancaiwei.app -twSkipOnboarding >/dev/null || true
sleep 25
xcrun simctl terminate "$DEVICE" com.tiancaiwei.app 2>/dev/null || true
sleep 2

# 动作库有 200 张图要解码；第一次直接落动作库会黑十几秒。
# 先单独暖一次，正式截图时它已经是热缓存。
xcrun simctl launch "$DEVICE" com.tiancaiwei.app -twSkipOnboarding -twTab lib >/dev/null || true
sleep 18
xcrun simctl terminate "$DEVICE" com.tiancaiwei.app 2>/dev/null || true
sleep 2

# 用启动参数直达页面：custom URL 在模拟器里会弹「Open in Persist?」，截不进干净的图。
snap() {
  local out="$1"
  # 冷启动要先解码图片、恢复数据；预热后仍留 15 秒给首帧。
  sleep 15
  for _ in 1 2 3; do
    sleep 3
    xcrun simctl io "$DEVICE" screenshot "$out" 2>/dev/null || true
    local size
    size=$(stat -f%z "$out" 2>/dev/null || echo 0)
    if [ "$size" -gt 100000 ]; then return 0; fi
    echo "screenshot looks blank ($size bytes), retrying: $out"
  done
  echo "::warning::截图可能还是黑屏：$out"
  return 1
}

shoot() {
  local out="$1"; shift
  # 黑屏不一定是等得不够，直接杀掉重开一次通常就恢复；
  # 只重拍不重开会一直对着同一张黑图。
  for attempt in 1 2; do
    xcrun simctl terminate "$DEVICE" com.tiancaiwei.app 2>/dev/null || true
    sleep 1
    xcrun simctl launch "$DEVICE" com.tiancaiwei.app -twSkipOnboarding -twSkipNotifyPrompt "$@" >/dev/null
    if snap "$out"; then return 0; fi
    echo "relaunching after blank frame (attempt $attempt): $out"
  done
  echo "::warning::重开两次仍可能黑屏：$out"
  return 0
}

# 首页首帧最重，冷启动多给 12 秒；后面的页面已经热了
sleep 12
shoot screenshots/01-home.png
shoot screenshots/02-library.png -twTab lib
shoot screenshots/03-move-detail.png -twMoveCode mv_01
shoot screenshots/04-flow.png -twTab train
shoot screenshots/05-diet.png -twTab meal
shoot screenshots/06-bio.png -twTab weight

# 3.79 随身记忆：今天 / 录音 / 复盘 / 日详情 / 设置 / 表盘
shoot screenshots/23-memory-today.png -twTab memory
shoot screenshots/24-memory-record.png -twTab memory -twMemoryTab record
shoot screenshots/25-memory-review.png -twTab memory -twMemoryTab review
shoot screenshots/26-memory-detail.png -twTab memory -twOpenMemoryDetail
shoot screenshots/27-memory-settings.png -twTab memory -twOpenMemorySettings
shoot screenshots/28-memory-faces.png -twTab memory -twOpenMemoryFaces

# 七套主题逐套起一次：首页之外再拍动作库 / 训练 / 饮食 / 身体，
# 避免只验收首页，主题在列表、图表和玻璃卡上翻车却看不出来。
for theme in mist ocean sunset forest sakura graphite cream; do
  shoot "screenshots/07-theme-${theme}.png" -twTheme "$theme"
  shoot "screenshots/14-theme-${theme}-library.png" -twTheme "$theme" -twTab lib
  shoot "screenshots/15-theme-${theme}-flow.png" -twTheme "$theme" -twTab train
  shoot "screenshots/16-theme-${theme}-diet.png" -twTheme "$theme" -twTab meal
  shoot "screenshots/17-theme-${theme}-bio.png" -twTheme "$theme" -twTab weight
done

# 训练页偶发在模拟器冷启动时只出黑底；暖机后补拍一次。
if [ "$(stat -f%z screenshots/04-flow.png 2>/dev/null || echo 0)" -le 200000 ]; then
  echo "retrying 04-flow after warm-up"
  shoot screenshots/04-flow.png -twTab train
fi

# 刚换掉的五组动作图逐张验收：详情页大图能直接看出动作对不对。
shoot screenshots/18-fix-bulgarian.png -twMoveCode mv_30
shoot screenshots/19-fix-wallsit.png -twMoveCode mv_42
shoot screenshots/20-fix-yraise.png -twMoveCode mv_52
shoot screenshots/21-fix-birddog.png -twMoveCode mv_73
shoot screenshots/22-fix-dragon.png -twMoveCode mv_88

# 主题选择卡本身也要有图：直接让首页把设置 sheet 打开。
shoot screenshots/12-theme-picker.png -twTheme mist -twOpenSettings

# 深色模式单独跑一套：首页 / 动作库 / 新动作详情 + 七套主题，
# 避免只验收浅色、深色下玻璃和文字糊成一片。
xcrun simctl ui "$DEVICE" appearance dark
sleep 2
shoot screenshots/08-dark-home.png -twTheme mist
shoot screenshots/13-theme-picker-dark.png -twTheme mist -twOpenSettings
shoot screenshots/09-dark-library.png -twTheme mist -twTab lib
shoot screenshots/10-dark-detail.png -twTheme mist -twMoveCode mv_89
for theme in mist ocean sunset forest sakura graphite cream; do
  shoot "screenshots/11-theme-dark-${theme}.png" -twTheme "$theme"
done
xcrun simctl ui "$DEVICE" appearance light

ls -lh screenshots
