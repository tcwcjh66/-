#!/bin/bash
# 3.84 当前外观验收：iPhone 七个主页 + 记忆四屏 + 主题页 + iPad 三组 Duo 双栏。
set -euo pipefail

PICK_DEVICE='import json,sys
d=json.load(sys.stdin)["devices"]
for runtime, devices in d.items():
    for x in devices:
        if sys.argv[1] in x["name"]:
            print(x["udid"]); raise SystemExit'
IPHONE=$(xcrun simctl list devices available -j | python3 -c "$PICK_DEVICE" iPhone)
IPAD=$(xcrun simctl list devices available -j | python3 -c "$PICK_DEVICE" iPad)
if [ -z "${IPHONE:-}" ]; then
  echo "::warning::没有可用 iPhone 模拟器"
  exit 1
fi
echo "iphone: $IPHONE"
echo "ipad: ${IPAD:-none}"

xcodebuild -project TianCaiWei.xcodeproj \
  -scheme TianCaiWei \
  -sdk iphonesimulator \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$IPHONE" \
  -derivedDataPath out-sim \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build 2>&1 | tee sim-build.log | tail -30

APP="out-sim/Build/Products/Debug-iphonesimulator/TianCaiWei.app"
[ -d "$APP" ] || APP=$(find out-sim -type d -name 'TianCaiWei.app' | head -1)
[ -d "$APP" ] || { echo "::warning::模拟器产物没找到"; exit 1; }
echo "app: $APP"

mkdir -p screenshots
for f in screenshots/*.png; do [ -e "$f" ] && rm -f "$f"; done

# macOS runner 没装 GNU timeout；自己包一层，避免 simctl 偶发永久挂住把整个 job 拖死。
limit() {
  local secs="$1"; shift
  "$@" &
  local pid=$!
  local i=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$i" -ge "$secs" ]; then
      kill -9 "$pid" 2>/dev/null || true
      return 124
    fi
    sleep 1
    i=$((i + 1))
  done
  wait "$pid"
}

boot_install() {
  local dev="$1"
  echo "booting $dev"
  limit 120 xcrun simctl boot "$dev" 2>/dev/null || true
  echo "waiting bootstatus $dev"
  limit 240 xcrun simctl bootstatus "$dev" -b || { echo "::warning::模拟器启动超时：$dev"; return 1; }
  echo "installing $dev"
  limit 180 xcrun simctl install "$dev" "$APP" || { echo "::warning::安装超时：$dev"; return 1; }
  echo "ready $dev"
}

snap() {
  local dev="$1" out="$2"; shift 2
  xcrun simctl terminate "$dev" com.tiancaiwei.app 2>/dev/null || true
  sleep 1
  limit 45 xcrun simctl launch "$dev" com.tiancaiwei.app -twSkipOnboarding -twSkipNotifyPrompt "$@" >/dev/null || true
  sleep "${SNAP_SLEEP:-14}"
  for _ in 1 2 3; do
    limit 30 xcrun simctl io "$dev" screenshot "$out" 2>/dev/null || true
    local size
    size=$(stat -f%z "$out" 2>/dev/null || echo 0)
    echo "$out $size bytes"
    if [ "$size" -gt 100000 ]; then return 0; fi
    sleep 4
  done
  echo "::warning::截图可能黑屏：$out"
}

if [ "${DUO_ONLY:-0}" != "1" ]; then
  boot_install "$IPHONE" || { echo "::warning::iPhone 模拟器没起来"; exit 1; }
  # 冷启动把图片缓存和首次引导彻底跑完
  limit 45 xcrun simctl launch "$IPHONE" com.tiancaiwei.app -twSkipOnboarding >/dev/null || true
  sleep 22
  xcrun simctl terminate "$IPHONE" com.tiancaiwei.app 2>/dev/null || true
  sleep 1

  if [ "${NIGHTGLASS_ONLY:-0}" = "1" ]; then
    # 夜琉璃专用：只拍改过 / 还没验的页，先拍洞悉三屏、主题和动作库，最后才是首页与训练。
    snap "$IPHONE" screenshots/08f-memory-nightglass.png -twTheme nightglass -twTab memory -twDemoData
    snap "$IPHONE" screenshots/08i-memory-record-nightglass.png -twTheme nightglass -twTab memory -twMemoryTab record -twDemoData
    snap "$IPHONE" screenshots/08j-memory-detail-nightglass.png -twTheme nightglass -twTab memory -twOpenMemoryDetail -twDemoData
    snap "$IPHONE" screenshots/08g-settings-nightglass.png -twTheme nightglass -twOpenSettings -twDemoData
    snap "$IPHONE" screenshots/08h-library-nightglass.png -twTheme nightglass -twTab lib -twDemoData
    snap "$IPHONE" screenshots/08b-home-nightglass.png -twTheme nightglass -twDemoData
    snap "$IPHONE" screenshots/08c-train-nightglass.png -twTheme nightglass -twTab train -twDemoData
    ls -lh screenshots
    exit 0
  fi

  if [ "${AUDIT_ONLY:-0}" = "1" ]; then
    # 3D 姿态审计专用：只拍 69 个姿态族的代表图 + 四个重点动作详情。
    # 12 张/页，69 族共 6 页；每页 220px，渲染压力远低于整套 21 张主题矩阵。
    for page in 0 1 2 3 4 5; do
      SNAP_SLEEP=30 snap "$IPHONE" "screenshots/40-pose-audit-$page.png" -twTab lib -twPoseAudit -twPoseAuditPage "$page"
    done
    snap "$IPHONE" screenshots/41-bench-detail.png -twMoveCode mv_01
    snap "$IPHONE" screenshots/42-bulgarian-detail.png -twMoveCode mv_30
    snap "$IPHONE" screenshots/43-cable-fly-detail.png -twMoveCode mv_06
    snap "$IPHONE" screenshots/44-dragonflag-detail.png -twMoveCode mv_88
    snap "$IPHONE" screenshots/45-dumbbell-curl.png -twMoveCode mv_55
    snap "$IPHONE" screenshots/46-dumbbell-bench.png -twMoveCode mv_03
    snap "$IPHONE" screenshots/47-dumbbell-pullover.png -twMoveCode mv_11
    snap "$IPHONE" screenshots/48-single-arm-row.png -twMoveCode mv_20
    ls -lh screenshots
    exit 0
  fi

  snap "$IPHONE" screenshots/01-home.png -twTheme rockdaily -twDemoData
  # 夜琉璃紧跟首页拍，避免全量矩阵在 20 分钟上限前还没走到深色主题。
  snap "$IPHONE" screenshots/08b-home-nightglass.png -twTheme nightglass -twDemoData
  snap "$IPHONE" screenshots/02-library.png -twTheme rockdaily -twTab lib
  snap "$IPHONE" screenshots/03-move-detail.png -twTheme rockdaily -twMoveCode mv_30
  snap "$IPHONE" screenshots/04-flow.png -twTheme rockdaily -twTab train
  snap "$IPHONE" screenshots/05-diet.png -twTheme rockdaily -twTab meal
  snap "$IPHONE" screenshots/06-bio.png -twTheme rockdaily -twTab weight
  snap "$IPHONE" screenshots/07-settings-theme.png -twTheme rockdaily -twOpenSettings
  snap "$IPHONE" screenshots/23-memory-today.png -twTheme rockdaily -twTab memory
  snap "$IPHONE" screenshots/24-memory-record.png -twTheme rockdaily -twTab memory -twMemoryTab record
  snap "$IPHONE" screenshots/25-memory-review.png -twTheme rockdaily -twTab memory -twMemoryTab review
  snap "$IPHONE" screenshots/28-memory-faces.png -twTheme rockdaily -twTab memory -twOpenMemoryFaces
  # 3.89 主题矩阵：七套非默认主题各拍一张首页，验证版式完全一致、只换颜色。
  snap "$IPHONE" screenshots/08-home-mist.png -twTheme mist -twDemoData
  snap "$IPHONE" screenshots/09-home-ocean.png -twTheme ocean -twDemoData
  snap "$IPHONE" screenshots/10-home-sunset.png -twTheme sunset -twDemoData
  snap "$IPHONE" screenshots/11-home-forest.png -twTheme forest -twDemoData
  snap "$IPHONE" screenshots/12-home-sakura.png -twTheme sakura -twDemoData
  snap "$IPHONE" screenshots/13-home-graphite.png -twTheme graphite -twDemoData
  snap "$IPHONE" screenshots/14-home-cream.png -twTheme cream -twDemoData
  # 再取训练 / 身体两页的非默认主题，确认页头、卡片和底部 Tab 也走同一套。
  snap "$IPHONE" screenshots/15-flow-ocean.png -twTheme ocean -twTab train
  snap "$IPHONE" screenshots/16-bio-ocean.png -twTheme ocean -twTab weight
  snap "$IPHONE" screenshots/17-settings-ocean.png -twTheme ocean -twOpenSettings

  # 训练页 / 饮食页偶发冷启动黑屏；暖机后各补拍一次，别让验收图缺页。
  if [ "$(stat -f%z screenshots/04-flow.png 2>/dev/null || echo 0)" -le 200000 ]; then
    echo "retrying 04-flow after warm-up"
    snap "$IPHONE" screenshots/04-flow.png -twTheme rockdaily -twTab train
  fi
  if [ "$(stat -f%z screenshots/05-diet.png 2>/dev/null || echo 0)" -le 200000 ]; then
    echo "retrying 05-diet after warm-up"
    snap "$IPHONE" screenshots/05-diet.png -twTheme rockdaily -twTab meal
  fi
fi

if [ "${CAPTURE_IPAD:-0}" = "1" ] && [ -n "${IPAD:-}" ] && boot_install "$IPAD"; then
  limit 45 xcrun simctl launch "$IPAD" com.tiancaiwei.app -twSkipOnboarding >/dev/null || true
  sleep 24
  xcrun simctl terminate "$IPAD" com.tiancaiwei.app 2>/dev/null || true
  sleep 1
  snap "$IPAD" screenshots/31-duo-home.png -twTab today
  snap "$IPAD" screenshots/32-duo-library.png -twTab lib
  snap "$IPAD" screenshots/33-duo-flow.png -twTab train
else
  echo "::warning::本轮未开启 iPad 截图（CAPTURE_IPAD=1 才拍），iPhone 截图不受影响"
fi

ls -lh screenshots
