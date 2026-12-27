# Persist · 原生 iOS / watchOS 健身与健康记录 App

Persist 是一个完全原生的 SwiftUI 工程：iPhone 主 App + Apple Watch App + 桌面/锁屏/控制中心小组件，围绕训练、饮食、身体数据、饮水、睡眠与随身记忆做本地优先的记录。数据默认只存本机（`UserDefaults` + `Documents`），不联网、不上传。

- Bundle ID：`com.tiancaiwei.app`
- 平台：iOS 17.0+ / watchOS 10.0+
- 当前版本：**3.114**（见 `VERSION` 与 `App/Pages/ChangeLogSheet.swift`）
- 工程生成：[XcodeGen](https://github.com/yonaskolb/XcodeGen)，配置在 `project.yml`，不提交 `.xcodeproj` 手改冲突

---

## 一、功能地图

| 模块 | 位置 | 说明 |
| --- | --- | --- |
| 今天 | `App/Pages/TodayPage.swift` | 首页主环、情绪卡、今日记录、饮水、周进度、备份提醒 |
| 训练 | `App/Pages/FlowPage.swift`、`PlanShareSheet.swift` | 计划训练日、逐组记录、片重微调、休息倒计时、Live Activity、手表联动、练后结算；方案卡长按分享 PST1. 口令，方案栏末尾粘贴口令导入并启用 |
| 训练历史 | `App/Pages/TrainingHistoryPage.swift`、`SessionDetailSheet.swift`、`MoveHistorySheet.swift`、`RecycleBinSheet.swift`、`App/Services/TWTrainingLog.swift`、`TWTrainingMaintenance.swift` | 全部记录按月归档与搜索、时间范围与按动作筛选、近 6 周节奏、本周肌群容量、动作进步榜与动作专属历史（含 PR 突破时间线）、动作小结、历史对比、备注、成绩单长图、训练专项 CSV；历史逐组明细可修正/补记/删组并重算 PR；删除进 7 天回收站，支持 8 秒撤销与逐条恢复 |
| 训练自动进阶 | `App/Services/TWProgression.swift`、`TWWeeklyPlanAdjust.swift` + `SessionSummarySheet.swift`、`WeeklyPlanAdjustSheet.swift` | 结算页按完成组数 / 次数上限 / RIR 给出 +2.5/+5 kg、保持或减载建议；训练页可按近 6 周节奏一键调整下周整套方案重量 / 组数并撤销 |
| 动作库 | `App/Pages/LibraryPage.swift`、`App/Data/MovePack*.swift` | 245 个动作、88 个精讲、实拍双帧、3D 姿态、搜索筛选 |
| 饮食 | `App/Pages/DietPage.swift`、`App/Services/Food*.swift` | 拍照识别、条码、常吃、速记 chips、营养拆分 |
| 身体 | `App/Pages/BodyPage.swift`、`App/Data/Memory.swift`、`App/Services/TWMuscleBalance.swift`、`TWLifestyleInsights.swift` 等 | 步数、睡眠、饮水、HRV、体重/围度、进度照、周报、本周肌群容量对照周目标（胸12/背14/腿16/肩10/手臂8/核心8）与弱项推荐；3.114 新增体重×训练吨位、蛋白/饮水达标与 HRV×训练容量联动卡 |
| 洞悉 | `App/Pages/MemoryPage.swift` 等 | 随身录音、每日复盘、胶囊架、角色图鉴 |
| 提醒中心 | `App/Pages/ReminderCenterSheet.swift`、`App/Services/TWNotify.swift` | 喝水/久坐/训练/称重/睡前/周报/到期统一配置，暂停今日、训练日单独时间、记水跳过下一次 |
| 备份 | `App/Data/TWBackup.swift`、`App/Pages/SettingsSheet.swift` | schema v3 + SHA-256 校验，自动备份 7 份、导入快照 3 份，可存「文件」/ iCloud Drive |
| 小组件 | `Widget/TWWidgets.swift`、`Shared/WidgetSnapshot.swift`、`Shared/QuickIntents.swift` | 今日目标、饮水、锁屏、StandBy、iOS 18 控制中心；App Group 可用时原地记水 |
| 手表 | `WatchApp/` | 独立训练、表盘、抬腕补水、逐组卡、离线队列补传、数码表冠调重量；3.112 新增 1Hz 暗夜紫琉璃息屏岛与 HRV/心情恢复卡；3.114 新增腕上训练看板卡与表盘本周次数 |
| 主题 | `App/ThemeCatalog.swift`、`App/ThemeTexture.swift` | 9 套主题（含夜琉璃强制深色），统一设计 token |

---

## 二、目录结构

```
App/              主 App 源码（Data / Pages / Services / Design / Assets.xcassets）
Shared/           主 App 与 Widget 共用（快照、快捷 Intent、表盘主题）
WatchApp/         watchOS 独立 App
Widget/           WidgetKit 扩展（桌面/锁屏/StandBy/控制中心）
Tests/            纯逻辑 XCTest 单测
UITests/          XCUITest 冒烟用例
Tools/            截图与验收脚本（capture_current.sh 等）
project.yml       XcodeGen 工程定义
.github/workflows/build-ipa.yml   GitHub Actions 云构建、测试与截图
VERSION           当前版本号（MARKETING_VERSION 同步）
```

---

## 三、构建与测试

### 云构建（无需 Mac）

推送到 GitHub 后在 Actions 手动触发 `build-ipa`，或让 `v3.76-compact` / `main` 的 PR 与每周定时任务自动跑测试：

1. GitHub 仓库 → **Actions** → `build-ipa` → **Run workflow**
2. 选择分支与 runner（默认 `macos-26-intel`，也可 `macos-15-intel` / `macos-15`）
3. 常用输入：
   - `tests_only` + `logic_only`：只跑单测
   - `tests_only`：跑单测 + UI 测试（失败即红）
   - `focus107`：构建后只拍 3.107 新页面（提醒中心、备份卡、结算自动进阶）
   - `focus108`：构建后只拍 3.108 新页面（全部训练记录、历史详情动作小结/备注/成绩单）
   - `focus109`：构建后只拍 3.109 新页面（训练记录时间范围筛选、详情与上次训练对比）
   - `focus110`：构建后只拍 3.110 新页面（训练记录里的近 6 周节奏与动作进步榜）
   - `focus111`：构建后只拍 3.111 新页面（单动作历史、动作筛选、下周计划调整）
   - `focus113`：构建后只拍 3.113 新页面（近 12 周训练日历热图、个人纪录榜、月度训练报告）
   - `focus114`：构建后只拍 3.114 新页面（日历点开当天训练与里程碑、月报/PR 分享、方案对比、身体×训练联动）
   - `focus112`：构建后只拍 3.112 新页面（历史肌群容量、PR 突破时间线、最近删除回收站、方案分享/导入）
   - `screenshots`：拍主要页面；`nightglass_only` / `focus105` / `focus106` 为历史验收分支
4. 产物在运行页 **Artifacts**：`TianCaiWei-unsigned-ipa`（未签名 IPA，需自签工具安装）、`screenshots`、`test-log`、`build-log`

版本号由 workflow 注入：`MARKETING_VERSION=3.114`，`CURRENT_PROJECT_VERSION = 300 + run_number`，commit 前 7 位写入 `TWCommit`。

### 本地构建（macOS + Xcode）

```bash
brew install xcodegen
xcodegen generate
open TianCaiWei.xcodeproj
```

命令行单测：

```bash
xcodebuild test -project TianCaiWei.xcodeproj \
  -scheme TianCaiWeiTests \
  -destination "platform=iOS Simulator,name=iPhone 16"
```

UI 测试：

```bash
xcodebuild test -project TianCaiWei.xcodeproj \
  -scheme TianCaiWei \
  -destination "platform=iOS Simulator,name=iPhone 16" \
  -only-testing:TianCaiWeiUITests -parallel-testing-enabled NO
```

> 单测 target 只编译被测纯逻辑文件（见 `project.yml` 的 `TianCaiWeiTests.sources`），不拉起整个 App；新增纯逻辑文件记得同步加入 sources。

### 离线质量门禁（无 Xcode 可跑）

```bash
python3 Tools/offline_quality_gate.py
```

一次检查：`VERSION` / `project.yml` / workflow / ChangeLog 版本一致，Swift 语法树（本机有 tree-sitter-swift 优先；macOS 自动退回 `swiftc -parse`），`Tools/*.sh bash -n`，`git diff --check`，单测 target 关键源文件登记，`Tests/Fixtures/backup_v*.json` 覆盖 schema 1/2/3 且校验和正确。CI 的 `Offline quality gate` 步骤会在构建前自动执行。

---

## 四、数据与备份

- 自动备份：每天首次启动后台写一份到 `Documents/twbackup/tw-yyyy-MM-dd.json`，自动保留最近 7 份
- 导入前快照：`tw-before-import-*.json`，保留最近 3 份
- 导出格式：JSON，`schemaVersion: 3`，包含 `checksum`（对除 checksum 外整份 JSON 排序键序列化后做 SHA-256）
- 导入校验（`TWBackup.inspect`）：拒绝非 JSON、非 Persist 文件、更高 schema 版本，以及校验和不匹配（schema ≥ 3 或带 checksum 字段时强制校验）；旧版无 checksum 的 schema 1/2 备份仍可恢复
- 迁移回归夹具：`Tests/Fixtures/backup_v1_minimal.json`、`backup_v2_legacy_records.json`、`backup_v3_full_3112.json`，由 `Tests/MigrationFixtureTests.swift` 守护
- 最近删除：`deletedSessions` 随导出/导入一起备份，本机保留 7 天后自动清理
- 设置 → 数据：可「存到『文件』/ iCloud Drive」、立即备份、恢复最近自动备份、从文件导入，并显示占用体积与失败原因
- 训练历史页：支持按当前搜索/筛选结果导出专项 CSV（训练汇总 + 每组 RIR/热身明细）；训练中默认保持屏幕常亮（可在设置关闭）

---

## 五、手表与小组件说明

- 手表逐组：手表点「完成一组」会写入本地离线队列（最多 50 条），通过 `sendMessage` 批量发送并等待 `watchSetsAck`；不可达时落 `applicationContext`，重连自动补传；手机端按事件 ID 持久去重
- 数码表冠：重量输入区支持 Digital Crown 0.5 kg 步进，带触觉反馈并同步到手机
- 小组件原地记水依赖 App Group（`TWWidgetStore.isShared`）。未配置 App Group 的免费签名环境会自动回退为深链打开 App 记水，不会失效
- iOS 18 控制中心按钮通过 `OpenPersistIntent` 打开 App 并走 `twfit://water?ml=250` / `twfit://train?start=1` 路由

---

## 六、开发约定

- 视觉：所有颜色/字号走 `TWColor` / `TWFont` token；新组件默认 `twGlass()` 玻璃材质；夜琉璃主题下需检查对比度
- 文案：中文、短句、直接说结果；更新日志只写用户能感知的变化
- 测试：纯逻辑优先放进独立 `enum`/`struct`（如 `TWProgression`、`TWReminderPlan`），单测目标不依赖 Store；UI 测试使用启动参数跳过引导（`-twSkipOnboarding -twSkipNotifyPrompt`）
- 资产：动作图位于 `App/Assets.xcassets/MoveMedia`，保持 JPEG 512px 级轻量资产；避免引入 HEIC 导致 `Assets.car` 膨胀
