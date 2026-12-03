# Persist · iPhone App 工程

原生 SwiftUI 工程：**XcodeGen 生成 `.xcodeproj`，GitHub Actions 出未签名 `.ipa`**。
不需要 Mac，改完 push 就能拿到新包。

| | |
|---|---|
| Bundle ID | `com.tiancaiwei.app` |
| 小组件 | `com.tiancaiwei.app.widget` |
| 手表 | `com.tiancaiwei.app.watchkitapp` |
| 当前版本 | 见仓库根 [`VERSION`](VERSION)（**唯一来源**） |
| 最低系统 | iOS 17.0 |

---

## 一、目录结构

```
project.yml                  ← 唯一的工程定义（三个 target：App / Widget / Watch）
VERSION                      ← 版本号唯一来源，CI 读它
App/
  App.swift                  ← @main，场景生命周期
  RootView.swift             ← 切页、深链落地、隐私锁
  Theme.swift                ← 配色、玻璃拟态、背景
  Intents.swift              ← Siri 口令（记水/记一组/记一餐/还能吃多少…）
  Shortcuts.swift            ← 长按图标、快捷动作
  AppInfo.swift              ← 版本号解析的唯一出口
  PrivacyInfo.xcprivacy      ← 隐私清单（Required Reason API）
  Data/                      ← Store 与纯数据层（FoodRank / FoodComposite / RestLive…）
  Services/                  ← 识别、通知、实况、陀螺仪、深链解析（DeepLink.swift）
  Pages/                     ← 五个 tab 与各面板
  Widgets/                   ← 环、曲线、动效（Motion.swift）
Widget/                      ← 主屏/锁屏/待机小组件
WatchApp/                    ← 手表 App
Shared/                      ← App 与 Widget 共用模型
Tests/                       ← 纯逻辑单测（无 UI）
scripts/
  verify-ipa.py              ← 出包自检（CI 最后一步，不合格就让构建红）
  optimize-assets.sh         ← 图片瘦身
.github/workflows/build-ipa.yml
```

> `ios/` 和 `www/` 是早期 Capacitor 壳留下的脚手架，**当前构建完全不用**，也没有被
> `project.yml` 引用。确认不需要网页版内容后可以整目录删掉。

---

## 二、版本号怎么走

```
VERSION  ──读──▶  CI（build-ipa.yml）  ──命令行覆盖──▶  三个 target
                                                      MARKETING_VERSION
                                                      CURRENT_PROJECT_VERSION
                                                      TW_COMMIT
```

- 想发新版：只改 `VERSION` 文件，push。
- 构建号自动取 `200 + run_number`，保证单调递增（低于线上版本会被 App Store 拒）。
- `TW_COMMIT` 写进包里，设置页和备份文件都能看到是哪个提交出的包。
- 本地直接开 Xcode 编译时，`project.yml` 里的默认值生效，不参与发版。
- **不要再往 `project.yml` 或工作流里写死版本号**——3.75 那次就是三处硬编码 3.70，
  结果「仓库跑出来的包」和「发出去的包」版本对不上，谁也复现不了。

---

## 三、出包

push 到 `main` 自动跑；也可以在 Actions 页面手动 `Run workflow`，
勾 `lite` 可以出一个**不带 Watch/Widget** 的瘦包（免费签名装不上扩展时用）。

产物：

| artifact | 内容 |
|---|---|
| `TianCaiWei-unsigned-ipa` | 未签名 ipa，交给 Sideloadly 签 |
| `dSYM` | 符号文件，线上崩溃定位用 |
| `build-log` | build / watch / test 三段日志 |

构建最后一步会跑 `scripts/verify-ipa.py`，检查清单：

- 三个 bundle 的版本号 / 构建号是否一致（扩展不一致，上传就被拒）
- `TWCommit` 是否一致（不一致说明某个 bundle 是旧产物复用进来的）
- 每个 bundle 根目录有没有 `PrivacyInfo.xcprivacy`
- 手表包有没有 `Assets.car` 或图标（缺了装上就是灰方块）
- 主二进制有没有 strip（符号表占比过大直接判不合格）
- `Assets.car` 占压缩后 ipa 的比例

本地也能跑：

```
python3 scripts/verify-ipa.py TianCaiWei-unsigned.ipa
```

---

## 四、图片瘦身（可选，能再省 3–4 MB）

`Assets.car` 通常是包里最大的一块（立绘 + 动作图鉴）。要在**生成工程之前**处理源图：

```
bash scripts/optimize-assets.sh --dry-run   # 先看能省多少
bash scripts/optimize-assets.sh             # 实际压缩（需 pngquant）
```

有损但质量 70–85，保 alpha，肉眼基本看不出。原图留 `.png.orig`，不满意直接覆盖回去。

---

## 五、装到手机（Windows + 免费 Apple ID）

免费签名 **7 天过期**，这是 Apple 的规则，不是包的问题。

1. 装 [Sideloadly](https://sideloadly.io) 和 Microsoft Store 的 **iTunes**（只要驱动，不必登录）。
2. iPhone 连电脑，点「信任此电脑」。
3. 把 ipa 拖进 Sideloadly，填 Apple ID（开了双重认证就用 App 专用密码）。
4. `Start`，走完后在手机：设置 → 通用 → VPN 与设备管理 → 信任你的 Apple ID。
5. iOS 17+ 可能还要开：设置 → 隐私与安全性 → 开发者模式。

---

## 六、能力与限制（写清楚，省得反复试）

| 能力 | 现状 |
|---|---|
| HealthKit（心率/HRV/睡眠/步数） | 代码就位，**需要 $99 开发者账号**开通 capability 并重新签名；免费签名会拒绝授权 |
| 小组件显示实时数据 | 免费签名没有 App Group，Widget 进程读不到主 App 数据，走的是既有快照方案 |
| 锁屏实况 / 灵动岛 | 已接（ActivityKit） |
| Siri / 快捷指令 | 已接（AppIntents），口令见设置页 |
| 深链 `twfit://` | 已接，解析在 `App/Services/DeepLink.swift`，有单测覆盖 |
| 后台音频 | `UIBackgroundModes: audio` 用于训练节拍器、语音提示音、睡眠录音，不是后台放音乐 |

---

## 七、常见问题

| 症状 | 处理 |
|---|---|
| ipa 装不上、提示不支持 | 免费签名装不了扩展时，用 `lite` 出包 |
| 装完闪退 | 多半是 7 天签名过期，重新签 |
| 小组件空白 | 打开一次主 App 让数据落盘；扩展不共享内存，靠快照 |
| Actions 不触发 | 确认 workflow 在仓库根 `.github/workflows/` 下 |
| 手表装不上 | 看构建日志里 `Stage watch app` 与 `Verify watch embed` 两步 |