#!/bin/bash
# 3.84 当前外观验收：iPhone 七个主页 + 记忆四屏 + 主题页 + iPad 三组 Duo 双栏。
set -euo pipefail

PICK_DEVICE='import json,sys
d=json.load(sys.stdin)["devices"]
for runtime, devices in d.items():
    for x in devices:
        if sys.argv[1] in x["name"]:
            print(x["udid"]); raise SystemExit'

# macOS runner 没装 GNU timeout；自己包一层，避免 simctl 偶发永久挂住把整个 job 拖死。
limit() {
  local secs="$1"; shift
  "$@" &
  local pid=$!
  local i=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$i" -ge "$secs" ]; then
      pkill -9 -P "$pid" 2>/dev/null || true
      kill -9 "$pid" 2>/dev/null || true
      return 124
    fi
    sleep 1
    i=$((i + 1))
  done
  wait "$pid"
}

# alarm 到点或收到终止信号时，把自己起的后台子进程一起带走，别让它们攥着 stdout 把 runner 卡死。
cleanup_children() {
  local k
  for k in $(pgrep -P $$ 2>/dev/null || true); do
    pkill -9 -P "$k" 2>/dev/null || true
    kill -9 "$k" 2>/dev/null || true
  done
}
trap 'cleanup_children; exit 124' ALRM TERM INT

# 设备列表也要限时 + 落文件再解析，避免管道被 simctl 卡住。
SIMLIST=$(mktemp)
limit 60 xcrun simctl list devices available -j >"$SIMLIST" 2>/dev/null || echo "::warning::simctl list 超时" >&2
IPHONE=$(python3 -c "$PICK_DEVICE" iPhone <"$SIMLIST" 2>/dev/null || true)
IPAD=$(python3 -c "$PICK_DEVICE" iPad <"$SIMLIST" 2>/dev/null || true)
rm -f "$SIMLIST"
if [ -z "${IPHONE:-}" ]; then
  echo "::warning::没有可用 iPhone 模拟器"
  exit 1
fi
echo "iphone: $IPHONE"
echo "ipad: ${IPAD:-none}"

limit 900 xcodebuild -project TianCaiWei.xcodeproj \
  -scheme TianCaiWei \
  -sdk iphonesimulator \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$IPHONE" \
  -derivedDataPath out-sim \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build > sim-build.log 2>&1 || { tail -60 sim-build.log; echo "::warning::模拟器构建失败或超时"; exit 1; }
tail -30 sim-build.log

APP="out-sim/Build/Products/Debug-iphonesimulator/TianCaiWei.app"
[ -d "$APP" ] || APP=$(find out-sim -type d -name 'TianCaiWei.app' | head -1)
[ -d "$APP" ] || { echo "::warning::模拟器产物没找到"; exit 1; }
echo "app: $APP"

mkdir -p screenshots
for f in screenshots/*.png; do [ -e "$f" ] && rm -f "$f"; done

boot_install() {
  local dev="$1"
  echo "booting $dev"
  limit 120 xcrun simctl boot "$dev" >/dev/null 2>&1 || true
  echo "waiting bootstatus $dev"
  limit 240 xcrun simctl bootstatus "$dev" -b >/dev/null 2>&1 || { echo "::warning::模拟器启动超时：$dev"; return 1; }
  echo "installing $dev"
  limit 180 xcrun simctl install "$dev" "$APP" >/dev/null 2>&1 || { echo "::warning::安装超时：$dev"; return 1; }
  echo "ready $dev"
}

snap() {
  local dev="$1" out="$2"; shift 2
  # 所有 simctl 调用都要有上限并断开 stdout/stderr：之前 terminate 偶发挂死会把整个 job 拖到超时。
  limit 20 xcrun simctl terminate "$dev" com.tiancaiwei.app >/dev/null 2>&1 || true
  sleep 1
  limit 45 xcrun simctl launch "$dev" com.tiancaiwei.app -twSkipOnboarding -twSkipNotifyPrompt "$@" >/dev/null 2>&1 || true
  sleep "${SNAP_SLEEP:-14}"
  for _ in 1 2 3; do
    limit 30 xcrun simctl io "$dev" screenshot "$out" >/dev/null 2>&1 || true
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
  limit 45 xcrun simctl launch "$IPHONE" com.tiancaiwei.app -twSkipOnboarding >/dev/null 2>&1 || true
  sleep 22
  limit 20 xcrun simctl terminate "$IPHONE" com.tiancaiwei.app >/dev/null 2>&1 || true
  sleep 1

  if [ "${NIGHTGLASS_ONLY:-0}" = "1" ]; then
    # 夜琉璃专用：只拍 3.104 改到的洞悉三屏 + 设置页；首页/训练/饮食/身体已在 3.103 验过。
    snap "$IPHONE" screenshots/08f-memory-nightglass.png -twTheme nightglass -twTab memory -twDemoData
    snap "$IPHONE" screenshots/08i-memory-record-nightglass.png -twTheme nightglass -twTab memory -twMemoryTab record -twDemoData
    snap "$IPHONE" screenshots/08j-memory-detail-nightglass.png -twTheme nightglass -twTab memory -twOpenMemoryDetail -twDemoData
    snap "$IPHONE" screenshots/08g-settings-nightglass.png -twTheme nightglass -twOpenSettings -twDemoData
    ls -lh screenshots
    exit 0
  fi

  # 3.114 兜底：旧工作流没有 FOCUS114 输入时，用 focus109_retake 触发 3.114 截图（仅当 VERSION=3.114）。
  if [ "${FOCUS114:-0}" = "1" ] || { [ "${FOCUS109_RETAKE:-0}" = "1" ] && [ "$(cat VERSION 2>/dev/null || true)" = "3.114" ]; }; then
    # 3.114 新页面验收：日历点开当天训练与里程碑、月报分享、方案对比、身体×训练联动（浅色/夜琉璃）。
    SNAP_SLEEP=24
    snap "$IPHONE" /tmp/focus114-warmup.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" /tmp/focus114-warmup2.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/26-calendar-day-sheet-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twScrollToCalendar -twOpenDayDemo
    snap "$IPHONE" screenshots/26b-calendar-day-sheet-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twScrollToCalendar -twOpenDayDemo
    snap "$IPHONE" screenshots/27-monthly-report-share-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenMonthlyReport
    snap "$IPHONE" screenshots/27b-monthly-report-share-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenMonthlyReport
    snap "$IPHONE" screenshots/28-plan-compare-mist.png -twTheme mist -twTab train -twDemoData -twOpenPlanCompare
    snap "$IPHONE" screenshots/28b-plan-compare-nightglass.png -twTheme nightglass -twTab train -twDemoData -twOpenPlanCompare
    snap "$IPHONE" screenshots/29-bio-lifestyle-mist.png -twTheme mist -twTab bio -twDemoData -twScrollToBioLifestyle
    snap "$IPHONE" screenshots/29b-bio-lifestyle-nightglass.png -twTheme nightglass -twTab bio -twDemoData -twScrollToBioLifestyle
    ls -lh screenshots
    exit 0
  fi

  if [ "${FOCUS113:-0}" = "1" ]; then
    # 3.113 新页面验收：近 12 周训练日历热图、个人纪录榜、月度训练报告（浅色/夜琉璃）。
    SNAP_SLEEP=24
    snap "$IPHONE" /tmp/focus113-warmup.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" /tmp/focus113-warmup2.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/23-training-calendar-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twScrollToCalendar
    snap "$IPHONE" screenshots/23b-training-calendar-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twScrollToCalendar
    snap "$IPHONE" screenshots/24-pr-board-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenPRBoard
    snap "$IPHONE" screenshots/24b-pr-board-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenPRBoard
    snap "$IPHONE" screenshots/25-monthly-report-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenMonthlyReport
    snap "$IPHONE" screenshots/25b-monthly-report-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenMonthlyReport
    ls -lh screenshots
    exit 0
  fi

  if [ "${FOCUS112:-0}" = "1" ]; then
    # 3.112 新页面验收：历史肌群容量、动作 PR 时间线、最近删除回收站、方案分享/导入（浅色/夜琉璃）。
    SNAP_SLEEP=24
    snap "$IPHONE" /tmp/focus112-warmup.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" /tmp/focus112-warmup2.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/19-history-muscle-week-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/19b-history-muscle-week-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/20-move-history-pr-timeline-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenMoveHistory 杠铃平板卧推
    snap "$IPHONE" screenshots/20b-move-history-pr-timeline-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenMoveHistory 杠铃平板卧推
    snap "$IPHONE" screenshots/21-recycle-bin-mist.png -twTheme mist -twTab train -twDemoHistory -twDemoRecycle -twOpenTrainingHistory -twOpenRecycle -twHistoryRange 30
    snap "$IPHONE" screenshots/22-plan-share-mist.png -twTheme mist -twTab train -twDemoData -twSharePlanIndex 0
    snap "$IPHONE" screenshots/22b-plan-import-nightglass.png -twTheme nightglass -twTab train -twDemoData -twOpenPlanImport -twPlanImportDemo
    ls -lh screenshots
    exit 0
  fi

  if [ "${FOCUS111:-0}" = "1" ]; then
    # 3.111 新页面验收：动作筛选、单动作历史、下周计划调整（浅色/夜琉璃）。
    SNAP_SLEEP=25
    snap "$IPHONE" /tmp/focus111-warmup.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twHistoryMove 杠铃划船
    snap "$IPHONE" /tmp/focus111-warmup2.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twHistoryMove 杠铃划船
    snap "$IPHONE" screenshots/17-training-history-move-filter-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twHistoryMove 杠铃划船
    snap "$IPHONE" screenshots/17b-training-move-history-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenMoveHistory 杠铃平板卧推
    snap "$IPHONE" screenshots/17c-training-move-history-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenMoveHistory 杠铃平板卧推
    snap "$IPHONE" screenshots/18-weekly-adjust-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenWeeklyAdjust
    snap "$IPHONE" screenshots/18b-weekly-adjust-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenWeeklyAdjust
    ls -lh screenshots
    exit 0
  fi

  if [ "${FOCUS110:-0}" = "1" ]; then
    # 3.110 新页面验收：全部训练记录里的近 6 周节奏与动作进步榜（浅色/夜琉璃）。
    # 先热身两次，避免首次冷启动还停在主屏；带近 30 天筛选，确保卧推两次记录都在范围内。
    SNAP_SLEEP=25
    snap "$IPHONE" /tmp/focus110-warmup.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" /tmp/focus110-warmup2.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/16-training-insights-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/16b-training-insights-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    ls -lh screenshots
    exit 0
  fi

  if [ "${FOCUS109:-0}" = "1" ]; then
    # 3.109 新页面验收：训练记录时间范围筛选、详情与上次训练对比（浅色/夜琉璃）。
    SNAP_SLEEP=24
    if [ "${FOCUS109_RETAKE:-0}" = "1" ]; then
      # 夜琉璃详情补拍：先热身历史页和详情页，避免模拟器偶发没接上启动参数。
      SNAP_SLEEP=26
      snap "$IPHONE" /tmp/focus109-retake-warmup.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
      snap "$IPHONE" /tmp/focus109-retake-detail.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenTrainingDetail
      snap "$IPHONE" screenshots/15b-training-compare-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenTrainingDetail
      ls -lh screenshots
      exit 0
    fi
    snap "$IPHONE" /tmp/focus109-warmup.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" /tmp/focus109-warmup2.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/14-training-history-range-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/14b-training-history-range-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30
    snap "$IPHONE" screenshots/15-training-compare-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenTrainingDetail
    snap "$IPHONE" screenshots/15b-training-compare-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twHistoryRange 30 -twOpenTrainingDetail
    ls -lh screenshots
    exit 0
  fi

  if [ "${FOCUS108:-0}" = "1" ]; then
    # 3.108 新页面验收：全部训练记录（浅色/夜琉璃）、历史训练详情（动作小结/备注/成绩单）。
    # 慢 runner 首拉/冷启动会晚几秒，多等一会并先热身一次，避免截到启动前黑屏或弹层还没出来。
    SNAP_SLEEP=24
    snap "$IPHONE" /tmp/focus108-warmup.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory
    # 慢 Intel runner 上首两次冷启动可能仍在首页；多热身一次再拍正式浅色历史页。
    snap "$IPHONE" /tmp/focus108-warmup2.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory
    snap "$IPHONE" screenshots/12-training-history-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory
    snap "$IPHONE" screenshots/12b-training-history-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory
    snap "$IPHONE" screenshots/13-training-detail-mist.png -twTheme mist -twTab train -twDemoHistory -twOpenTrainingHistory -twOpenTrainingDetail
    snap "$IPHONE" screenshots/13b-training-detail-nightglass.png -twTheme nightglass -twTab train -twDemoHistory -twOpenTrainingHistory -twOpenTrainingDetail
    ls -lh screenshots
    exit 0
  fi

  if [ "${FOCUS107:-0}" = "1" ]; then
    # 3.107 新页面验收：提醒中心（浅色/夜琉璃）、设置数据备份卡、训练结算自动进阶建议。
    # 首次安装后的第一拉偶尔还停在主屏/截图通道超时，先热身一次，正式 09 是第二次启动。
    snap "$IPHONE" /tmp/focus107-warmup.png -twTheme mist -twOpenSettings -twOpenReminderCenter -twReminderDemo
    snap "$IPHONE" screenshots/09-reminder-center-mist.png -twTheme mist -twOpenSettings -twOpenReminderCenter -twReminderDemo
    snap "$IPHONE" screenshots/09b-reminder-center-nightglass.png -twTheme nightglass -twOpenSettings -twOpenReminderCenter -twReminderDemo
    snap "$IPHONE" screenshots/10-settings-backup-mist.png -twTheme mist -twOpenSettings -twScrollBackup -twDemoData
    snap "$IPHONE" screenshots/10b-settings-backup-nightglass.png -twTheme nightglass -twOpenSettings -twScrollBackup -twDemoData
    snap "$IPHONE" screenshots/11-summary-advice-mist.png -twTheme mist -twTab train -twAutoAdvice
    snap "$IPHONE" screenshots/11b-summary-advice-nightglass.png -twTheme nightglass -twTab train -twAutoAdvice
    ls -lh screenshots
    exit 0
  fi

  if [ "${FOCUS106:-0}" = "1" ]; then
    # 3.106 新页面验收：提醒中心浅色 / 夜琉璃、HEIC 动作库与详情、训练逐组卡、首页。
    snap "$IPHONE" screenshots/09-reminder-center-mist.png -twTheme mist -twOpenSettings -twOpenReminderCenter -twReminderDemo
    snap "$IPHONE" screenshots/09b-reminder-center-nightglass.png -twTheme nightglass -twOpenSettings -twOpenReminderCenter -twReminderDemo
    snap "$IPHONE" screenshots/01-home-3106.png -twTheme mist -twDemoData
    snap "$IPHONE" screenshots/02-library-heic.png -twTheme rockdaily -twTab lib
    snap "$IPHONE" screenshots/03-move-detail-heic.png -twTheme rockdaily -twMoveCode mv_201
    snap "$IPHONE" screenshots/04-flow-session-3106.png -twTheme rockdaily -twTab train -twAutoStart -twAutoSets
    ls -lh screenshots
    exit 0
  fi

  if [ "${FOCUS105:-0}" = "1" ]; then
    # 3.105 新增页面验收 + 3.104 夜琉璃四屏补验。
    snap "$IPHONE" screenshots/01-home-mood-mist.png -twTheme mist -twDemoData
    snap "$IPHONE" screenshots/01b-home-mood-nightglass.png -twTheme nightglass -twDemoData
    snap "$IPHONE" screenshots/04-flow-session.png -twTheme rockdaily -twTab train -twAutoStart -twAutoSets
    snap "$IPHONE" screenshots/06-bio-overview.png -twTheme rockdaily -twTab weight -twDemoData
    snap "$IPHONE" screenshots/05-diet-quick.png -twTheme rockdaily -twTab meal
    snap "$IPHONE" screenshots/02-library-245.png -twTheme rockdaily -twTab lib
    snap "$IPHONE" screenshots/08f-memory-nightglass.png -twTheme nightglass -twTab memory -twDemoData
    snap "$IPHONE" screenshots/08i-memory-record-nightglass.png -twTheme nightglass -twTab memory -twMemoryTab record -twDemoData
    snap "$IPHONE" screenshots/08j-memory-detail-nightglass.png -twTheme nightglass -twTab memory -twOpenMemoryDetail -twDemoData
    snap "$IPHONE" screenshots/08g-settings-nightglass.png -twTheme nightglass -twOpenSettings -twDemoData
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
