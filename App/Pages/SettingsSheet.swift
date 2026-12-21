import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var showReset = false
    @State private var showCopied = false
    @State private var showGoal = false
    @State private var showStatus = false
    @State private var showManualHealth = false
    @State private var showLog = false
    @State private var exportURL: URL?
    @State private var csvURL: URL?
    @State private var learnCount = FoodLearn.count
    @State private var notifyDenied = false
    @State private var showImporter = false
    @State private var importAlert = false
    @State private var importMsg = ""
    @State private var sideloadText: String = TWSideload.dayText
    @State private var altIcon: String? = nil
    @State private var iconMsg: String = ""
    @State private var showChangelog = false
    @State private var showReminderCenter = false
    @State private var showRestoreAuto = false
    @State private var lastAutoAt: Date?
    @State private var backupFlash: String = ""
    @State private var showExporter = false
    @State private var exportText = ""
    @State private var lockOK = TWLock.canUse
    @AppStorage("tw.home.hidePlateau") private var hidePlateau = false
    @AppStorage("tw.home.hideWeek") private var hideWeek = false
    @AppStorage("tw.home.hideTrend") private var hideTrend = false
    @AppStorage("tw.home.hideTip") private var hideTip = false
    @AppStorage("tw.dayLive.on") private var dayLiveOn = true
    @AppStorage("tw.keepAwakeWorkout.v1") private var keepAwakeWorkout = true
    @StateObject private var themeMgr = TWThemeManager.shared
    @State private var themeDraft = TWThemeManager.shared.current.id

    private var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        // 构建号 + commit 前 7 位：手机上装的是哪一版，一眼能对上
        let c = Bundle.main.infoDictionary?["TWCommit"] as? String ?? ""
        return c.isEmpty ? "\(v) · build \(b)" : "\(v) · build \(b) · \(c)"
    }

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.4))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack {
                        Text("设置")
                            .font(.tw(26, .heavy))
                            .foregroundStyle(TWColor.ink)
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.tw(13, .bold))
                                .foregroundStyle(TWColor.ink2)
                                .frame(width: 34, height: 34)
                                .background { Circle().fill(TWColor.glass(0.6)) }
                        }
                        .buttonStyle(.twQuiet)
                    }

                    overviewCard
                    themeCard
                    dayLiveCard
                    notifyCard
                    homeCard
                    healthCard
                    sideloadCard
                    goalCard
                    gearCard
                    scheduleCard
                    iconCard
                    lockCard
                    dataCard.id("dataCard")
                    statusCard
                    logCard
                    aboutCard
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
            .onAppear {
                if ProcessInfo.processInfo.arguments.contains("-twScrollBackup") {
                    // 夜琉璃主题首帧布局/材质加载较慢，单次 1.1s 滚动会落空；分三次兜底落位。
                    for delay in [1.0, 1.6, 2.2] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                proxy.scrollTo("dataCard", anchor: .top)
                            }
                        }
                    }
                }
            }
            }
        }
        .sheet(isPresented: $showStatus) {
            SystemStatusSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showGoal) {
            GoalSheet()
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showManualHealth) {
            ManualHealthSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showChangelog) {
            ChangeLogSheet()
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showLog) {
            LogSheet()
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showReminderCenter) {
            ReminderCenterSheet()
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .onAppear {
            exportURL = store.exportJSONFile()
            lastAutoAt = TWBackup.lastAutoAt
            if ProcessInfo.processInfo.arguments.contains("-twOpenReminderCenter") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    showReminderCenter = true
                }
            }
            Task { notifyDenied = await TWNotify.denied() }
        }
        .alert("用最近一份自动备份覆盖当前数据？", isPresented: $showRestoreAuto) {
            Button("恢复", role: .destructive) { restoreLatestAuto() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("恢复前会自动留存当前数据的回滚快照。")
        }
        .confirmationDialog("确定清空全部数据？", isPresented: $showReset, titleVisibility: .visible) {
            Button("清空", role: .destructive) { store.resetAll() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("体重、围度、训练记录、饮食记录、收藏都会删掉，无法恢复。")
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.json],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let info = try TWBackup.inspect(data)
                    let n = try store.importJSON(data)
                    // 导入后旧导出文件还是导入前的快照，立刻重建，避免分享到过期数据
                    exportURL = store.exportJSONFile()
                    csvURL = nil
                    importMsg = "恢复完成（schema \(info.schema)，校验通过）：\(info.meals) 餐 · \(info.sessions) 次训练 · \(info.weightLogs) 条体重"
                } catch {
                    importMsg = (error as? LocalizedError)?.errorDescription ?? "这个文件读不了"
                }
                importAlert = true
            case .failure:
                importMsg = "没有选中文件"
                importAlert = true
            }
        }
        .alert("恢复数据", isPresented: $importAlert) {
            Button("好", role: .cancel) {}
        } message: {
            Text(importMsg)
        }
        .fileExporter(isPresented: $showExporter,
                      document: TWBackupDocument(text: exportText),
                      contentType: .json,
                      defaultFilename: TWBackup.defaultExportName()) { result in
            switch result {
            case .success:
                // 存到「文件」即视为本机已有备份，刷新上次导出时间与分享用快照
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "tw.lastExport.v1")
                exportURL = store.exportJSONFile()
                backupFlash = "已存到「文件」/ iCloud Drive · 校验和已写入"
                lastAutoAt = TWBackup.lastAutoAt
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            case .failure(let error):
                backupFlash = "导出失败：\(error.localizedDescription)"
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("数据概览")
                .font(.tw(15, .bold))
                .foregroundStyle(TWColor.ink)

            HStack(spacing: 0) {
                metric(title: "有记录", value: "\(store.logs.count)", unit: "天", tint: TWColor.blue)
                divider
                metric(title: "训练", value: "\(store.sessions.count)", unit: "次", tint: TWColor.purple)
                divider
                metric(title: "饮食", value: "\(store.meals.count)", unit: "餐", tint: TWColor.mint)
                divider
                metric(title: "收藏", value: "\(store.favoriteMoves.count)", unit: "个", tint: TWColor.coral)
            }
        }
        .padding(16)
        .twGlass()
    }

    /// 锁屏息屏岛：参考片里最有辨识度的一处，做成可关的常驻实况卡。
    private var dayLiveCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.inset.filled.and.person.filled")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.violet)
                VStack(alignment: .leading, spacing: 1) {
                    Text("锁屏息屏岛")
                        .font(.tw(15, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text("1Hz · 暗夜紫琉璃")
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer()
                Toggle("", isOn: $dayLiveOn)
                    .labelsHidden()
                    .tint(TWColor.purple)
            }

            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.05, green: 0.03, blue: 0.11),
                                                      Color(red: 0.16, green: 0.08, blue: 0.26)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 104, height: 92)
                    VStack(spacing: 2) {
                        Image("avatar")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 42)
                        Text("37%")
                            .font(.tw(23, .heavy, .rounded))
                            .foregroundStyle(.white)
                        Text("水 1250 ml")
                            .font(.tw(8.5, .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("锁屏 / 灵动岛常驻：今日完成度、饮水、训练组数。")
                        .font(.tw(11.5))
                        .foregroundStyle(TWColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("点卡上的 +300 ml 直接记水；关掉立即收卡。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(dayLiveOn
                 ? "已开启。锁屏看不到时，去系统设置 → Persist → 实时活动，确认允许。"
                 : "已关闭，不会占用锁屏。")
                .font(TWFont.micro)
                .foregroundStyle(dayLiveOn ? TWColor.mint : TWColor.ink3)
        }
        .padding(16)
        .twGlass()
        .onChange(of: dayLiveOn) { _, on in
            TWDayLive.setEnabled(on, store: store)
        }
    }

    private var homeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.3.group")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.purple)
                Text("首页卡片")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
            }

            toggleLine(icon: "exclamationmark.triangle",
                       tint: TWColor.amber,
                       title: "停滞提醒",
                       detail: "某个动作很久没进步时，在首页提示",
                       on: Binding(get: { !hidePlateau }, set: { hidePlateau = !$0 }))
            toggleLine(icon: "calendar",
                       tint: TWColor.mint,
                       title: "本周打卡",
                       detail: "这周练了几天、还差几次",
                       on: Binding(get: { !hideWeek }, set: { hideWeek = !$0 }))
            toggleLine(icon: "chart.xyaxis.line",
                       tint: TWColor.blue,
                       title: "趋势",
                       detail: "体重、训练量这些长期曲线",
                       on: Binding(get: { !hideTrend }, set: { hideTrend = !$0 }))
            toggleLine(icon: "lightbulb",
                       tint: TWColor.coral,
                       title: "今日建议",
                       detail: "根据恢复度给的一条小建议",
                       on: Binding(get: { !hideTip }, set: { hideTip = !$0 }))

            Text("只影响首页显示，数据一条都不会少。")
                .font(TWFont.micro)
                .foregroundStyle(TWColor.ink3)
        }
        .padding(16)
        .twGlass()
    }


    /// 选中主题的实时迷你首页：版式和岩团完全一致，只换颜色。
    private var themePreview: some View {
        let t = TWTheme.find(themeDraft)
        return HStack(spacing: 14) {
            TWThemeMiniPreview(theme: t)
            VStack(alignment: .leading, spacing: 6) {
                Text("实时预览")
                    .font(.tw(9.5, .semibold))
                    .tracking(1.2)
                    .foregroundStyle(TWColor.ink3)
                Text(t.name)
                    .font(.tw(24, .heavy))
                    .foregroundStyle(TWColor.ink)
                Text(t.tagline)
                    .font(.tw(11.5, .medium))
                    .foregroundStyle(TWColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    ForEach(Array(t.swatches.enumerated()), id: \.offset) { _, c in
                        Circle().fill(c).frame(width: 12, height: 12)
                    }
                }
                Spacer(minLength: 2)
                if t.id == themeMgr.current.id {
                    Label("正在使用", systemImage: "checkmark.circle.fill")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(t.brand)
                } else {
                    Text("预览中 · 点下面应用")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(t.brand)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(scheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.58))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(t.brand.opacity(0.16), lineWidth: 0.8)
                }
        }
        .animation(.easeInOut(duration: 0.22), value: themeDraft)
    }

    private var themeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "paintpalette")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.purple)
                Text("界面主题")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("\(TWTheme.all.count) 套")
                    .font(TWFont.micro)
                    .foregroundStyle(TWColor.ink3)
            }

            themePreview

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 9),
                                GridItem(.flexible(), spacing: 9)], spacing: 9) {
                ForEach(TWTheme.all) { t in
                    let darkCard = scheme == .dark || t.id == "nightglass"
                    Button {
                        withAnimation(.snappy(duration: 0.18)) { themeDraft = t.id }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 4) {
                                ForEach(Array(t.swatches.enumerated()), id: \.offset) { _, c in
                                    Circle().fill(c).frame(width: 9, height: 9)
                                }
                                Spacer(minLength: 0)
                                if themeDraft == t.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(TWFont.micro.weight(.bold))
                                        .foregroundStyle(t.brand)
                                }
                            }
                            Text(t.name)
                                .font(.tw(12.5, .bold))
                                .foregroundStyle(TWColor.ink)
                            Text(t.tagline)
                                .font(.tw(9.5, .medium))
                                .foregroundStyle(TWColor.ink3)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background {
                            ZStack {
                                LinearGradient(colors: (darkCard ? t.darkBG : t.lightBG)
                                                    .map { Color(uiColor: $0) },
                                               startPoint: .topLeading,
                                               endPoint: .bottomTrailing)
                                // 卡片里也带一点主题自己的材质，选之前就能看出差别。
                                TWThemeTexture(theme: t, strength: 0.9, compact: true)
                                    .opacity(0.9)
                                Circle()
                                    .fill((darkCard ? Color(uiColor: t.brandDark)
                                                    : Color(uiColor: t.brandLight)).opacity(0.30))
                                    .frame(width: 78, height: 78)
                                    .blur(radius: 24)
                                    .offset(x: -42, y: -34)
                                Circle()
                                    .fill((darkCard ? Color(uiColor: t.accentDark)
                                                    : Color(uiColor: t.accentLight)).opacity(0.24))
                                    .frame(width: 70, height: 70)
                                    .blur(radius: 24)
                                    .offset(x: 44, y: 30)
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(darkCard
                                          ? Color.white.opacity(themeDraft == t.id ? 0.10 : 0.075)
                                          : TWColor.glass(themeDraft == t.id ? 0.16 : 0.38))
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(themeDraft == t.id ? t.brand.opacity(0.55) : .clear, lineWidth: 1)
                        }
                    }
                    .buttonStyle(.twQuiet)
                    .environment(\.colorScheme, darkCard ? .dark : scheme)
                    .accessibilityIdentifier("themeCard-\(t.id)")
                    .accessibilityLabel("\(t.name)，\(t.tagline)")
                    .accessibilityAddTraits(themeDraft == t.id ? .isSelected : [])
                }
            }

            if themeDraft != themeMgr.current.id {
                Button {
                    themeMgr.apply(themeDraft)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { dismiss() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(TWFont.micro.weight(.bold))
                        Text("应用主题")
                            .font(.tw(12.5, .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                 startPoint: .leading, endPoint: .trailing))
                    }
                }
                .buttonStyle(.twQuiet)
            }

            Text("九套主题共用同一套首页、页头、卡片和底部标签栏，只换品牌色与背景色；蛋白、碳水、心率这些语义色不变。")
                .font(.tw(10))
                .foregroundStyle(TWColor.ink3)
        }
        .padding(16)
        .twGlass()
    }

    private var notifyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("提醒")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                if notifyDenied {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Text("去系统开启")
                            .font(.tw(11.5, .bold))
                            .foregroundStyle(TWColor.coral)
                    }
                    .buttonStyle(.twQuiet)
                }
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    showReminderCenter = true
                } label: {
                    HStack(spacing: 3) {
                        Text("提醒中心")
                            .font(.tw(11.5, .bold))
                        Image(systemName: "chevron.right")
                            .font(.tw(8.5, .bold))
                    }
                    .foregroundStyle(TWColor.purple)
                }
                .buttonStyle(.twQuiet)
                .accessibilityIdentifier("reminderCenterEntry")
            }

            ForEach(TWNotify.Kind.allCases) { k in
                HStack(spacing: 11) {
                    Image(systemName: k.icon)
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(TWNotify.isOn(k) ? TWColor.purple : TWColor.ink3)
                        .frame(width: 32, height: 32)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill((TWNotify.isOn(k) ? TWColor.purple : TWColor.ink3).opacity(0.12))
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(k.label)
                            .font(TWFont.body.weight(.semibold))
                            .foregroundStyle(TWColor.ink)
                        Text(k.detail)
                            .font(TWFont.micro)
                            .foregroundStyle(TWColor.ink3)
                    }
                    Spacer(minLength: 0)
                    Toggle("", isOn: notifyBinding(k))
                        .labelsHidden()
                        .tint(TWColor.purple)
                }
                .padding(.vertical, 3)

                if k != TWNotify.Kind.allCases.last {
                    Rectangle().fill(TWColor.ink3.opacity(0.10)).frame(height: 0.6)
                }
            }

            Rectangle().fill(TWColor.ink3.opacity(0.10)).frame(height: 0.6)

            toggleLine(icon: "drop.circle",
                       tint: TWColor.blue,
                       title: "图标角标",
                       detail: "桌面图标显示今天还差几杯水",
                       on: Binding(
                        get: { TWBadge.isOn },
                        set: { on in
                            TWBadge.isOn = on
                            if !on { TWBadge.clear() }
                            else { TWBadge.refresh(left: store.waterTarget - store.waterCups) }
                        }))

            toggleLine(icon: "waveform",
                       tint: TWColor.pink,
                       title: "倒计时提醒",
                       detail: "休息还剩 10 秒时说一句",
                       on: Binding(
                        get: { TWVoice.countdownOn },
                        set: { TWVoice.countdownOn = $0 }))

            toggleLine(icon: "sun.max",
                       tint: TWColor.amber,
                       title: "训练时屏幕常亮",
                       detail: "训练进行中不自动锁屏，结束或切到后台后恢复",
                       on: $keepAwakeWorkout)

            toggleLine(icon: "calendar.badge.plus",
                       tint: TWColor.mint,
                       title: "训练写进日历",
                       detail: "练完在系统日历留一条",
                       on: Binding(
                        get: { TWCalendar.isOn },
                        set: { on in
                            TWCalendar.isOn = on
                            if on { Task { _ = await TWCalendar.requestAccess() } }
                        }))

            toggleLine(icon: "checklist",
                       tint: TWColor.coral,
                       title: "训练写进提醒事项",
                       detail: "开练时把动作放进「Persist 训练」清单，练完自动勾掉",
                       on: Binding(
                        get: { TWReminders.isOn },
                        set: { on in
                            TWReminders.isOn = on
                            if on { Task { _ = await TWReminders.requestAccess() } }
                        }))

            Text("提醒与训练辅助都在本机生效，不联网；关掉不会影响已有记录。")
                .font(TWFont.micro)
                .foregroundStyle(TWColor.ink3)
        }
        .padding(16)
        .twGlass()
    }

    private func toggleLine(icon: String, tint: Color, title: String, detail: String,
                            on: Binding<Bool>) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(TWFont.body.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.12))
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.ink)
                Text(detail)
                    .font(TWFont.micro)
                    .foregroundStyle(TWColor.ink3)
            }
            Spacer(minLength: 0)
            Toggle("", isOn: on)
                .labelsHidden()
                .tint(tint)
        }
        .padding(.vertical, 3)
    }

    private func notifyBinding(_ k: TWNotify.Kind) -> Binding<Bool> {
        Binding(
            get: { TWNotify.isOn(k) },
            set: { on in
                TWNotify.set(k, on)
                if on {
                    Task {
                        let ok = await TWNotify.requestPermission()
                        await MainActor.run {
                            if !ok { notifyDenied = true }
                        }
                    }
                }
                TWNotify.reschedule()
            }
        )
    }

    /// 免费签名没有 HealthKit，健康数据只能手填；这里留一个入口，别让它变成死路
    private var healthCard: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            showManualHealth = true
        } label: {
            HStack(spacing: 11) {
                Image(systemName: "heart.text.square")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.coral)
                    .frame(width: 32, height: 32)
                    .background {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(TWColor.coral.opacity(0.12))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text("手动健康数据")
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(TWColor.ink)
                    Text(healthSummary)
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.tw(10, .bold))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(16)
            .twGlass()
        }
        .buttonStyle(.twQuiet)
    }

    private var healthSummary: String {
        var parts: [String] = []
        if store.manualSleepMin > 0 {
            parts.append(String(format: "睡眠 %.1f h", Double(store.manualSleepMin) / 60))
        }
        if store.manualRestingHR > 0 { parts.append("静息 \(store.manualRestingHR) bpm") }
        if store.manualHRV > 0 { parts.append("HRV \(store.manualHRV) ms") }
        return parts.isEmpty
            ? "免费签名读不到 HealthKit，手填三行就能算恢复度"
            : "已手填：" + parts.joined(separator: " · ")
    }

    private var sideloadCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("免费签名")
                    .font(.tw(14.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer(minLength: 0)
                Text(sideloadText)
                    .font(TWFont.micro.weight(.bold))
                    .foregroundStyle(TWSideload.daysLeft <= 2 ? TWColor.coral : TWColor.mint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background {
                        Capsule().fill((TWSideload.daysLeft <= 2 ? TWColor.coral : TWColor.mint).opacity(0.12))
                    }
            }
            Text("7 天到期要重签一次。第 5 天会推一条提醒；重装前先在下面「数据」里导出一份 JSON 双保险。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)

            if TWSideload.daysLeft <= 2, let exportURL {
                ShareLink(item: exportURL, subject: Text("Persist到期前备份")) {
                    HStack(spacing: 7) {
                        Image(systemName: "square.and.arrow.up")
                        Text("到期前先导出一份备份")
                    }
                    .font(.tw(11.5, .bold))
                    .foregroundStyle(TWColor.coral)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background { Capsule().fill(TWColor.coral.opacity(0.12)) }
                }
                .buttonStyle(.twQuiet)
            }

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                let t = TWSideload.reset()
                TWNotify.scheduleExpiry(installAt: t)
                sideloadText = TWSideload.dayText
            } label: {
                Text("我刚重装过，重新计时")
                    .font(TWFont.caption.weight(.bold))
                    .foregroundStyle(TWColor.purple)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background { Capsule().fill(TWColor.purple.opacity(0.12)) }
            }
            .buttonStyle(.twQuiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .twGlass()
    }

    // MARK: - 器械

    /// 只勾手上有或能用的，计划编辑和换动作就只从这些里出
    private var gearCard: some View {
        let gears = ["哑铃", "杠铃", "器械", "自重", "弹力带"]
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "dumbbell.fill")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.blue)
                Text("我有什么器械")
                    .font(.tw(16, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("\(store.ownedGear.count)/\(gears.count)")
                    .font(TWFont.micro.weight(.semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            Text("计划编辑与换动作只从勾选的器械里挑；至少留一项。")
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(gears, id: \.self) { g in
                    let on = store.ownedGear.contains(g)
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        if on {
                            if store.ownedGear.count > 1 { store.ownedGear.remove(g) }
                        } else {
                            store.ownedGear.insert(g)
                        }
                        store.persist()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .font(TWFont.micro.weight(.semibold))
                                .foregroundStyle(on ? TWColor.mint : TWColor.ink3)
                            Text(g)
                                .font(.tw(12.5, .semibold))
                                .foregroundStyle(on ? TWColor.ink : TWColor.ink3)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(TWColor.glass(on ? 0.6 : 0.3))
                        }
                    }
                    .buttonStyle(.twQuiet)
                }
            }
        }
        .padding(16)
        .twGlass()
    }

    // MARK: - 图标

    /// 训练日：选了就按这几天提醒，不选按平时习惯猜
    private var scheduleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "calendar.badge.clock")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.blue)
                Text("训练日")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                GlassPill(text: store.trainWeekdays.isEmpty ? "按习惯" : "已排 \(store.trainWeekdays.count) 天",
                          tint: store.trainWeekdays.isEmpty ? TWColor.ink3 : TWColor.mint)
            }

            HStack(spacing: 6) {
                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { w in
                    let on = store.trainWeekdays.contains(w)
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        if on { store.trainWeekdays.remove(w) } else { store.trainWeekdays.insert(w) }
                        store.persistSoon()
                    } label: {
                        Text(TWStore.weekdayName(w))
                            .font(.tw(13, on ? .heavy : .medium))
                            .foregroundStyle(on ? .white : TWColor.ink2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(on
                                          ? AnyShapeStyle(LinearGradient(colors: [TWColor.blue, TWColor.purple],
                                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                                          : AnyShapeStyle(TWColor.glass(0.55)))
                            }
                    }
                    .buttonStyle(.twQuiet)
                }
            }

            Text(store.trainWeekdays.isEmpty
                 ? "不选就按你平时练的日子提醒；选了就只看这几天，今天没排也能手动开练。"
                 : "首页会写今天该练还是休息，训练提醒也只落在这几天。")
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .twGlass()
    }

    /// 应用锁：Face ID / 设备密码，挡的是界面不是数据
    private var lockCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                Image(systemName: "lock.shield")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.violet)
                Text("隐私")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                if !lockOK {
                    GlassPill(text: "设备不支持", tint: TWColor.amber)
                }
            }

            Toggle(isOn: Binding(
                get: { store.lockEnabled },
                set: { on in
                    store.lockEnabled = on
                    store.persistSoon()
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("打开 App 要验证")
                        .font(.tw(13.5, .semibold))
                        .foregroundStyle(TWColor.ink)
                    Text("切到后台就上锁，回来用 Face ID 或设备密码解锁")
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink3)
                }
            }
            .tint(TWColor.violet)
            .disabled(!lockOK)

            Text(lockOK ? "只挡界面，数据还是只在本机；忘了密码可以去系统设置里关掉。" : "这台设备没设 Face ID 也没设密码，先去系统设置里加一个再来开。")
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .twGlass()
    }

    private var autoBackupLine: String {
        guard let d = lastAutoAt else { return "还没有自动备份 · 每天会存一份在 App 内" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        let st = TWBackup.autoStats()
        return "最近自动备份 \(f.string(from: d)) · \(st.count)/7 份 · \(TWBackup.sizeText(st.bytes))"
    }

    private var backupStatusText: String {
        if !backupFlash.isEmpty { return backupFlash }
        if let err = TWBackup.lastError { return err }
        return autoBackupLine
    }

    private var hasBackupError: Bool {
        if !backupFlash.isEmpty { return backupFlash.hasPrefix("备份失败") || backupFlash.hasPrefix("导出失败") }
        return TWBackup.lastError != nil
    }

    private func restoreLatestAuto() {
        guard let url = TWBackup.latestAuto(), let data = try? Data(contentsOf: url) else {
            importMsg = "没找到可恢复的自动备份"
            importAlert = true
            return
        }
        do {
            let info = try TWBackup.inspect(data)
            let n = try store.importJSON(data)
            exportURL = store.exportJSONFile()
            csvURL = nil
            importMsg = "已从自动备份恢复（schema \(info.schema)）：\(info.meals) 餐 · \(info.sessions) 次训练 · \(info.weightLogs) 条体重"
            backupFlash = "已从自动备份恢复"
            lastAutoAt = TWBackup.lastAutoAt
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            importMsg = "自动备份恢复失败：\(error.localizedDescription)"
        }
        importAlert = true
    }

    /// 距离上次导出多久，超过 14 天变琥珀色
    private var backupLine: String {
        guard let days = store.backupDays else { return "还没导出过 · 重装会丢，先存一份" }
        if days <= 0 { return "上次导出：今天" }
        return "上次导出：\(days) 天前" + (store.backupStale ? " · 该存一份了" : "")
    }

    private var iconCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "app.dashed")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.purple)
                Text("桌面图标")
                    .font(.tw(16, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                if let altIcon {
                    Text(altIcon == "AppIcon-Mono" ? "单色线" : "默认")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                }
            }
            Text("换图标不用重装，桌面立刻变。")
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)

            HStack(spacing: 10) {
                iconOption(nil, "疾速 P", "原色渐变")
                iconOption("AppIcon-Mono", "单色线", "白字深底")
            }

            if !iconMsg.isEmpty {
                Text(iconMsg)
                    .font(.tw(10))
                    .foregroundStyle(TWColor.coral)
            }
        }
        .padding(16)
        .twGlass()
        .onAppear { altIcon = UIApplication.shared.alternateIconName }
    }

    private func iconOption(_ name: String?, _ title: String, _ sub: String) -> some View {
        let on = altIcon == name
        return Button {
            guard UIApplication.shared.supportsAlternateIcons else {
                iconMsg = "这台设备的系统版本不支持换图标"
                return
            }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            UIApplication.shared.setAlternateIconName(name) { err in
                DispatchQueue.main.async {
                    if let err {
                        iconMsg = "换失败：\(err.localizedDescription)"
                    } else {
                        iconMsg = ""
                        altIcon = name
                    }
                }
            }
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(on ? TWColor.purple.opacity(0.18) : TWColor.glass(0.35))
                    .frame(height: 58)
                    .overlay {
                        Image(systemName: on ? "checkmark.seal.fill" : "app.fill")
                            .font(.tw(20, .semibold))
                            .foregroundStyle(on ? TWColor.purple : TWColor.ink3)
                    }
                Text(title)
                    .font(.tw(11.5, on ? .bold : .medium))
                    .foregroundStyle(TWColor.ink)
                Text(sub)
                    .font(.tw(9.5))
                    .foregroundStyle(TWColor.ink3)
            }
            .frame(maxWidth: .infinity)
            .padding(10)
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(TWColor.glass(on ? 0.6 : 0.3))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(on ? TWColor.purple.opacity(0.5) : .clear, lineWidth: 1)
            }
        }
        .buttonStyle(.twQuiet)
    }

    private var goalCard: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            showGoal = true
        } label: {
            HStack(spacing: 11) {
                Image(systemName: "target")
                    .font(.tw(15, .semibold))
                    .foregroundStyle(TWColor.purple)
                    .frame(width: 34, height: 34)
                    .background {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(TWColor.purple.opacity(0.12))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text("目标设置")
                        .font(.tw(14.5, .semibold))
                        .foregroundStyle(TWColor.ink)
                    Text("\(Int(store.dietTarget)) kcal · 蛋白 \(Int(store.proteinGoal)) g · 水 \(store.waterTarget) 杯")
                        .font(.tw(11.5))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(TWFont.micro.weight(.bold))
                    .foregroundStyle(TWColor.ink3)
            }
        }
        .buttonStyle(.twQuiet)
        .padding(16)
        .twGlass()
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("数据")
                .font(.tw(15, .bold))
                .foregroundStyle(TWColor.ink)

            ShareLink(item: exportURL ?? FileManager.default.temporaryDirectory,
                      subject: Text("Persist数据备份")) {
                HStack(spacing: 11) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.tw(15, .semibold))
                        .foregroundStyle(TWColor.blue)
                        .frame(width: 34, height: 34)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(TWColor.blue.opacity(0.12))
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("导出全部数据")
                            .font(.tw(14.5, .semibold))
                            .foregroundStyle(TWColor.ink)
                        Text("JSON 文件 · 存到「文件」或发给自己")
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink3)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(TWFont.micro.weight(.bold))
                        .foregroundStyle(TWColor.ink3)
                }
            }
            .buttonStyle(.twQuiet)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                exportText = store.exportJSON()
                showExporter = true
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: "folder.badge.plus")
                        .font(.tw(15, .semibold))
                        .foregroundStyle(TWColor.mint)
                        .frame(width: 34, height: 34)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(TWColor.mint.opacity(0.12))
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("存到「文件」/ iCloud Drive")
                            .font(.tw(14.5, .semibold))
                            .foregroundStyle(TWColor.ink)
                        Text("带版本与 SHA-256 校验，换机也能导入")
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink3)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(TWFont.micro.weight(.bold))
                        .foregroundStyle(TWColor.ink3)
                }
            }
            .buttonStyle(.twQuiet)
            .accessibilityIdentifier("exportToFilesButton")

            Text(backupLine)
                .font(TWFont.micro)
                .foregroundStyle(store.backupStale ? TWColor.amber : TWColor.ink3)
                .padding(.leading, 45)

            Rectangle().fill(TWColor.ink3.opacity(0.12)).frame(height: 0.7)

            HStack(spacing: 11) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.tw(15, .semibold))
                    .foregroundStyle(TWColor.purple)
                    .frame(width: 34, height: 34)
                    .background {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(TWColor.purple.opacity(0.12))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text("自动备份")
                        .font(.tw(14.5, .semibold))
                        .foregroundStyle(TWColor.ink)
                    Text(backupStatusText)
                        .font(.tw(11.5))
                        .foregroundStyle(hasBackupError ? TWColor.coral : TWColor.ink3)
                        .accessibilityIdentifier("autoBackupLine")
                }
                Spacer(minLength: 0)
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    let ok = TWBackup.backupNow { store.exportJSON() }
                    lastAutoAt = TWBackup.lastAutoAt
                    if ok {
                        let st = TWBackup.autoStats()
                        backupFlash = "已备份到本机 · 保留最近 7 份 · 共 \(TWBackup.sizeText(st.bytes))"
                    } else {
                        backupFlash = TWBackup.lastError ?? "备份失败，稍后再试"
                    }
                    UINotificationFeedbackGenerator().notificationOccurred(ok ? .success : .error)
                } label: {
                    Text("立即备份")
                        .font(.tw(11.5, .bold))
                        .foregroundStyle(TWColor.purple)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background { Capsule().fill(TWColor.purple.opacity(0.12)) }
                }
                .buttonStyle(.twQuiet)
                .accessibilityIdentifier("backupNowButton")
            }

            if TWBackup.latestAuto() != nil {
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    showRestoreAuto = true
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: "arrow.uturn.backward.circle")
                            .font(.tw(15, .semibold))
                            .foregroundStyle(TWColor.amber)
                            .frame(width: 34, height: 34)
                            .background {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(TWColor.amber.opacity(0.12))
                            }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("恢复最近自动备份")
                                .font(.tw(14.5, .semibold))
                                .foregroundStyle(TWColor.ink)
                            Text("用 App 内最近一份自动备份覆盖当前数据")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(TWFont.micro.weight(.bold))
                            .foregroundStyle(TWColor.ink3)
                    }
                }
                .buttonStyle(.twQuiet)
                .accessibilityIdentifier("restoreAutoButton")
            }

            Rectangle().fill(TWColor.ink3.opacity(0.12)).frame(height: 0.7)

            HStack(spacing: 11) {
                Image(systemName: "sparkles")
                    .font(.tw(15, .semibold))
                    .foregroundStyle(TWColor.amber)
                    .frame(width: 34, height: 34)
                    .background {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(TWColor.amber.opacity(0.12))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text("识别学习")
                        .font(.tw(14.5, .semibold))
                        .foregroundStyle(TWColor.ink)
                    Text(learnCount == 0
                         ? "认过并确认的包装词会记在这里，下次直接命中"
                         : "已记住 \(learnCount) 个包装词，认得越来越准")
                        .font(.tw(11.5))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 0)
                if learnCount > 0 {
                    Button("清空") {
                        FoodLearn.forgetAll()
                        learnCount = 0
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    }
                    .font(TWFont.caption.weight(.bold))
                    .foregroundStyle(TWColor.ink3)
                    .buttonStyle(.twQuiet)
                }
            }

            if let csvURL {
                ShareLink(item: csvURL, subject: Text("Persist数据 CSV")) {
                    HStack(spacing: 11) {
                        Image(systemName: "tablecells")
                            .font(.tw(15, .semibold))
                            .foregroundStyle(TWColor.mint)
                            .frame(width: 34, height: 34)
                            .background {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(TWColor.mint.opacity(0.12))
                            }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("导出 CSV 表格")
                                .font(.tw(14.5, .semibold))
                                .foregroundStyle(TWColor.ink)
                            Text("训练 / 饮食 / 体重 / 围度 · Excel 直接打开")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(TWFont.micro.weight(.bold))
                            .foregroundStyle(TWColor.ink3)
                    }
                }
                .buttonStyle(.twQuiet)
            } else {
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    csvURL = store.exportCSVFile()
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: "tablecells")
                            .font(.tw(15, .semibold))
                            .foregroundStyle(TWColor.mint)
                            .frame(width: 34, height: 34)
                            .background {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(TWColor.mint.opacity(0.12))
                            }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("导出 CSV 表格")
                                .font(.tw(14.5, .semibold))
                                .foregroundStyle(TWColor.ink)
                            Text("点一下生成，再点分享给电脑")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(TWFont.micro.weight(.bold))
                            .foregroundStyle(TWColor.ink3)
                    }
                }
                .buttonStyle(.twQuiet)
            }

            Rectangle().fill(TWColor.ink3.opacity(0.12)).frame(height: 0.7)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showImporter = true
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.tw(15, .semibold))
                        .foregroundStyle(TWColor.mint)
                        .frame(width: 34, height: 34)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(TWColor.mint.opacity(0.12))
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("从备份恢复")
                            .font(.tw(14.5, .semibold))
                            .foregroundStyle(TWColor.ink)
                        Text("选之前导出的 JSON，把历史捡回来")
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink3)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(TWFont.micro.weight(.bold))
                        .foregroundStyle(TWColor.ink3)
                }
            }
            .buttonStyle(.twQuiet)

            Rectangle().fill(TWColor.ink3.opacity(0.12)).frame(height: 0.7)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showReset = true
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: "trash")
                        .font(.tw(15, .semibold))
                        .foregroundStyle(TWColor.coral)
                        .frame(width: 34, height: 34)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(TWColor.coral.opacity(0.12))
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("清空全部数据")
                            .font(.tw(14.5, .semibold))
                            .foregroundStyle(TWColor.ink)
                        Text("删除本机所有记录，不可恢复")
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink3)
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(16)
        .twGlass()
    }

    private var statusCard: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            showStatus = true
        } label: {
            HStack(spacing: 11) {
                Image(systemName: "stethoscope")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.mint)
                    .frame(width: 28, height: 28)
                    .background { Circle().fill(TWColor.mint.opacity(0.14)) }
                VStack(alignment: .leading, spacing: 2) {
                    Text("运行状态")
                        .font(.tw(13.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text("备份份数 · 数据体积 · 手表同步 · 剩余天数")
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(TWFont.micro.weight(.bold))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(14)
            .twGlass(radius: 18)
        }
        .buttonStyle(.twQuiet)
    }

    /// 最近发生过什么：识别耗时、备份失败、数据迁移，都在这里
    private var logCard: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            showLog = true
        } label: {
            HStack(spacing: 11) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.blue)
                    .frame(width: 32, height: 32)
                    .background {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(TWColor.blue.opacity(0.12))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text("诊断日志")
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(TWColor.ink)
                    Text(TWLog.recent.isEmpty ? "还没有记录，出了问题再来这儿看" : "最近 \(TWLog.recent.count) 条 · 点开可复制")
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.tw(10, .bold))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(16)
            .twGlass()
        }
        .buttonStyle(.twQuiet)
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("关于")
                .font(.tw(15, .bold))
                .foregroundStyle(TWColor.ink)

            infoRow("版本", versionText)
            infoRow("签名方式", "免费 Apple ID 侧载")
            infoRow("数据存储", "只在本机，不上传")
            infoRow("动作库", "\(allMoves.count) 个 · 方案 \(planTemplates.count) 套")
            infoRow("心率来源", "指尖 PPG / 手动 / 快捷指令回传")

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showChangelog = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(TWFont.micro.weight(.bold))
                    Text("这一版改了什么")
                        .font(TWFont.caption.weight(.bold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.tw(10, .bold))
                }
                .foregroundStyle(TWColor.blue)
            }
            .buttonStyle(.twQuiet)

            Text("所有身体数据来自 iPhone 自身传感器或你手动输入，不含模拟数据。手表数据需要 HealthKit 授权，免费签名下不可用。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .padding(16)
        .twGlass()
    }

    private var divider: some View {
        Rectangle()
            .fill(TWColor.ink3.opacity(0.16))
            .frame(width: 0.8, height: 28)
    }

    private func metric(title: String, value: String, unit: String, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.tw(10.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.tw(18, .heavy))
                    .foregroundStyle(tint)
                Text(unit)
                    .font(.tw(10))
                    .foregroundStyle(TWColor.ink3)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.tw(12.5, .medium))
                .foregroundStyle(TWColor.ink3)
            Spacer()
            Text(value)
                .font(.tw(12.5, .semibold))
                .foregroundStyle(TWColor.ink2)
                .multilineTextAlignment(.trailing)
        }
    }
}

/// 设置页里的迷你首页：结构固定，只从主题取色，选主题前先看到真实版式。
private struct TWThemeMiniPreview: View {
    let theme: TWTheme
    @Environment(\.colorScheme) private var scheme

    /// 夜琉璃是暗色主题，就算系统是浅色，缩略图也必须给暗底。
    private var looksDark: Bool { theme.id == "nightglass" || scheme == .dark }
    private var bg: [UIColor] { looksDark ? theme.darkBG : theme.lightBG }
    private var weekNames: [String] { ["一", "二", "三", "四", "五", "六", "日"] }
    private var cardFill: Color { looksDark ? Color.white.opacity(0.09) : Color.white.opacity(0.94) }
    private var trace: Color { looksDark ? Color.white.opacity(0.11) : Color.black.opacity(0.06) }
    private var selectedInk: Color { looksDark ? Color.black.opacity(0.82) : .white }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("今天")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(theme.brand).frame(width: 7, height: 7)
                    Circle().fill(theme.accent).frame(width: 7, height: 7)
                    Circle().fill(TWColor.mint).frame(width: 7, height: 7)
                }
            }

            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 6, weight: .bold))
                    .foregroundStyle(theme.brand)
                Text("让 AI 帮你记")
                    .font(.system(size: 6.5, weight: .semibold))
                    .foregroundStyle(TWColor.ink2)
                Spacer(minLength: 0)
                Circle()
                    .fill(theme.brand)
                    .frame(width: 10, height: 10)
            }
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background { Capsule().fill(cardFill) }

            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    VStack(spacing: 2) {
                        Text(weekNames[i])
                            .font(.system(size: 5.5, weight: .medium))
                            .foregroundStyle(TWColor.ink3)
                        Text("\(7 + i)")
                            .font(.system(size: 7, weight: .bold, design: .rounded))
                            .foregroundStyle(i == 1 ? selectedInk : TWColor.ink)
                            .frame(width: 14, height: 14)
                            .background { Circle().fill(i == 1 ? TWColor.ink : .clear) }
                        Circle()
                            .fill(i == 1 ? theme.accent : .clear)
                            .frame(width: 2.5, height: 2.5)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(cardFill)
                VStack(spacing: 3) {
                    ZStack {
                        Circle()
                            .stroke(trace, lineWidth: 4)
                            .frame(width: 64, height: 64)
                        Circle()
                            .trim(from: 0, to: 0.72)
                            .stroke(
                                AngularGradient(
                                    colors: [theme.brand, theme.accent, theme.brand2, TWColor.pink, theme.brand],
                                    center: .center
                                ),
                                style: StrokeStyle(lineWidth: 5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .frame(width: 64, height: 64)
                        Text("50%")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(TWColor.ink)
                    }
                    HStack(spacing: 8) {
                        miniMetric("活动", theme.brand)
                        miniMetric("锻炼", theme.accent)
                        miniMetric("站立", theme.brand2)
                    }
                }
            }
            .frame(height: 96)

            HStack(spacing: 3) {
                ForEach(0..<6, id: \.self) { i in
                    VStack(spacing: 2) {
                        Circle()
                            .fill(i == 0 ? TWColor.ink : TWColor.ink3.opacity(0.55))
                            .frame(width: 4, height: 4)
                        RoundedRectangle(cornerRadius: 1, style: .continuous)
                            .fill(i == 0 ? TWColor.ink : TWColor.ink3.opacity(0.35))
                            .frame(width: 7, height: 1.5)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
            .background { Capsule().fill(cardFill) }
        }
        .padding(8)
        .frame(width: 150, height: 250)
        .background {
            ZStack {
                LinearGradient(
                    colors: bg.map { Color(uiColor: $0) },
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                TWThemeTexture(theme: theme, strength: 0.55, compact: true)
                    .opacity(0.7)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.black.opacity(0.07), lineWidth: 0.8)
        }
        .shadow(color: Color.black.opacity(0.10), radius: 10, x: 0, y: 6)
        .environment(\.colorScheme, looksDark ? .dark : .light)
    }

    private func miniMetric(_ label: String, _ color: Color) -> some View {
        VStack(spacing: 1) {
            Circle().fill(color).frame(width: 2.5, height: 2.5)
            Text(label)
                .font(.system(size: 5, weight: .medium))
                .foregroundStyle(TWColor.ink3)
        }
    }
}
