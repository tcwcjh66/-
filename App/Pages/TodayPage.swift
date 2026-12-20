import SwiftUI
import UIKit

struct TodayPage: View {
    @EnvironmentObject var store: TWStore
    @EnvironmentObject var live: TWLive
    @State private var appeared = false
    @State private var showSettings = false
    @State private var showSearch = false
    @State private var showWaterLog = false
    @StateObject private var memory = TWMemoryStore.shared
    @ObservedObject private var phone = PhoneLink.shared
    @ObservedObject private var theme = TWThemeManager.shared
    @Environment(\.colorScheme) private var scheme
    @State private var showMemoryRecorder = false
    @State private var showRingInfo = false
    @State private var homePickOffset = 0
    /// 首页卡片显隐：设置里能关掉不想看的那几张
    @AppStorage("tw.home.hidePlateau") private var hidePlateau = false
    @AppStorage("tw.home.hideWeek") private var hideWeek = false
    @AppStorage("tw.home.hideTrend") private var hideTrend = false
    @AppStorage("tw.home.hideTip") private var hideTip = false
    /// 备份提醒点叉后静默 7 天，不要每次打开都顶在首屏
    @AppStorage("tw.backupSnooze") private var backupSnooze = 0.0
    /// 每天的情绪打卡（yyyy-MM-dd → mood id），首页卡片显示最近一条。
    @State private var moodLog: [String: String] = TWMoodLog.load()
    var onOpenFlow: () -> Void = {}
    var onOpenMove: (String) -> Void = { _ in }

    private var homePicks: [MovePick] {
        TrainingEcosystem.todayPicks(store: store, offset: homePickOffset)
    }

    /// 只换色的小圆点：岩团沿用薄荷，其余主题用各自的强调色。
    private var themeDot: Color {
        theme.current.id == "rockdaily" ? TWColor.mint : theme.current.accent
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.bottom, 8)
            // 参考片首屏：标题下面先问「你此刻情绪怎样？」，再是七日条和大环。
            moodHeroCard
                .padding(.bottom, 8)
            rockDateStrip
                .padding(.bottom, 8)
            if let issue = store.saveIssue {
                saveBanner(issue)
                    .padding(.bottom, 10)
            }
            VStack(spacing: 9) {
                // 所有主题共用岩团的「中央粗环 + 角色 + 百分比」主卡；
                // 主题只负责换色，不再各自排一套首页。
                VStack(spacing: 0) {
                    RockDailyHero()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            showRingInfo = true
                        }
                        .accessibilityHint("轻点查看每一项怎么算出来的")
                    recoveryBar
                }
                .twGlass(radius: 28)

                // 3.100 把核心数据提到首屏：先看今天做了什么，再看训练和工具。
                todayRecordCard
                    .twGlass(radius: 20)

                // 身体数据紧跟在今日记录后面，不再被周进度和备份提醒挤到第二屏。
                statsRow

                todayTrainCard
                    .twGlass(radius: 20)

                waterQuick
                    .twGlass(radius: 18)

                memoryQuick
                    .twGlass(radius: 18)

                if firstRun { firstRunCard }

                // 备份提醒和低频卡片往后放：不挡首屏的环、记录和身体数据。
                if store.backupStale, Date().timeIntervalSince1970 >= backupSnooze {
                    backupBanner
                }

                if !hidePlateau, let p = store.plateau, !store.isDeloadWeek {
                    plateauCard(p)
                        .twGlass(radius: 20)
                }

                if !hideWeek {
                    weekGridCard
                        .twGlass(radius: 20)
                }

                if !hideTrend {
                    trendCard
                        .twGlass(radius: 20)
                }

                if !hideTip {
                    tipCard
                        .twGlass(radius: 20)
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .onAppear {
            withAnimation(.easeOut(duration: 0.5)) { appeared = true }
            let args = ProcessInfo.processInfo.arguments
            // 模拟器截图专用：给情绪卡造一条昨天的记录，不改真实用户数据。
            if args.contains("-twDemoData"), moodLog.isEmpty {
                let y = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                moodLog = TWMoodLog.record("calm", day: DateFormatter.twDay.string(from: y))
            }
            // 模拟器截图专用：直接打开设置页，验收主题选择卡本身。
            if args.contains("-twOpenSettings") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    showSettings = true
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showSearch) {
            GlobalSearchSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showWaterLog) {
            WaterLogSheet()
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showRingInfo) {
            RingInfoSheet()
                .environmentObject(store)
                .presentationDetents([.height(460), .large])
                .presentationCornerRadius(26)
        }
        .sheet(isPresented: $showMemoryRecorder) {
            MemoryRecorderSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
    }

    /// 平台期提醒：连续三周总吨位没再创新高，给两条最直接的出路
    private func plateauCard(_ p: TWPlateau) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.coral)
                Text("卡在平台期了")
                    .font(.tw(14.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer(minLength: 0)
                GlassPill(text: "\(p.weeks) 周没涨", tint: TWColor.coral)
            }
            Text("最好的一周是 \(p.bestWeek) 的 \(Int(p.best)) kg，上周 \(Int(p.last)) kg。连着几周不涨，多半是量堆够了、恢复没跟上。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) { store.toggleDeloadWeek() }
                } label: {
                    Text("这周按减载练")
                        .font(.tw(11.5, .bold))
                        .foregroundStyle(TWColor.coral)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background { Capsule().fill(TWColor.coral.opacity(0.13)) }
                }
                .buttonStyle(.twQuiet)

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    NotificationCenter.default.post(name: .twShortcut, object: "train")
                } label: {
                    Text("去换计划")
                        .font(.tw(11.5, .bold))
                        .foregroundStyle(TWColor.purple)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background { Capsule().fill(TWColor.purple.opacity(0.13)) }
                }
                .buttonStyle(.twQuiet)

                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
    }

    /// 自动备份失败时的一条细横幅，点叉能关掉，不挡内容
    private func saveBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(TWFont.micro.weight(.bold))
                .foregroundStyle(TWColor.amber)
            Text(text)
                .font(TWFont.micro)
                .foregroundStyle(TWColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { store.saveIssue = nil } label: {
                Image(systemName: "xmark")
                    .font(.tw(10, .bold))
                    .foregroundStyle(TWColor.ink3)
                    .padding(4)
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .twGlass(radius: 14)
    }

    /// 备份提醒：超过两周没导出就挂一条，侧载重装前心里有数
    private var backupBanner: some View {
        HStack(spacing: 6) {
            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showSettings = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                        .font(TWFont.micro.weight(.bold))
                        .foregroundStyle(TWColor.amber)
                    Text(store.backupDays == nil
                         ? "还没导出过备份 · 点这里存一份"
                         : "上次备份 \(store.backupDays ?? 0) 天前 · 点这里再存一份")
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink2)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.tw(9, .bold))
                        .foregroundStyle(TWColor.ink3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.twQuiet)

            Button {
                backupSnooze = Date().timeIntervalSince1970 + 7 * 86400
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: "xmark")
                    .font(.tw(9, .bold))
                    .foregroundStyle(TWColor.ink3)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .twGlass(radius: 14)
    }

    /// 今天一条数据都没有：新装第一天，或者刚清空过
    private var firstRun: Bool {
        store.stepsForDisplay == 0 && store.meals.isEmpty && store.sessions.isEmpty
    }

    private var firstRunCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.purple)
                Text("第一天，从这三件开始")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer(minLength: 0)
            }

            hintLine("1", "定个目标", "「我的」→ 填体重和目标，四环才有分母", TWColor.purple)
            hintLine("2", "拍第一餐", "「饮食」→ 拍包装或搜食物，热量自动算", TWColor.mint)
            hintLine("3", "练第一次", "选个方案点「开始今天的训练」，记下来的组会进曲线", TWColor.blue)

            Text("想测心率就「身体」→ 指尖轻压后置镜头，20 秒出数。不测也能用。")
                .font(.tw(10))
                .foregroundStyle(TWColor.ink3)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onOpenFlow()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.circle.fill")
                        .font(TWFont.body.weight(.bold))
                    Text("去训练")
                        .font(.tw(13.5, .bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .buttonStyle(.twQuiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .twGlass()
    }

    private func hintLine(_ n: String, _ title: String, _ detail: String, _ tint: Color) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text(n)
                .font(.tw(10, .bold))
                .foregroundStyle(tint)
                .frame(width: 18, height: 18)
                .background { Circle().fill(tint.opacity(0.14)) }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.ink)
                Text(detail)
                    .font(TWFont.micro)
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                // 所有主题共用同一个近黑大标题；日期交给下面的七日条，不再重复一行
                Text("今天")
                    .font(.tw(34, .heavy))
                    .foregroundStyle(TWColor.ink)
            }
            Spacer()
            HStack(spacing: 8) {
                rockHeaderButton("sparkles", tint: theme.current.brand) {
                    showSearch = true
                }
                rockHeaderButton("waveform", tint: theme.current.accent) {
                    showMemoryRecorder = true
                }
                rockHeaderButton("gearshape.fill", tint: TWColor.mint) {
                    showSettings = true
                }
            }
        }
    }

    private func rockHeaderButton(_ icon: String, tint: Color,
                                  action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Image(systemName: icon)
                .font(.tw(14, .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background {
                    Circle().fill(tint.opacity(0.14))
                }
        }
        .buttonStyle(.twQuiet)
    }

    /// 顶部的「让 AI 帮你记」入口，对应日期条上方的搜索/记忆胶囊。
    private var rockAIPill: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showMemoryRecorder = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.tw(12, .bold))
                    .foregroundStyle(theme.current.brand)
                Text("让 AI 帮你记")
                    .font(.tw(12.5, .semibold))
                    .foregroundStyle(TWColor.ink2)
                Spacer(minLength: 4)
                Image(systemName: "mic.fill")
                    .font(.tw(11, .bold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background { Circle().fill(theme.current.brand) }
            }
            .padding(.leading, 13)
            .padding(.trailing, 5)
            .frame(height: 44)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(scheme == .dark
                          ? Color.white.opacity(0.075)
                          : Color(red: 1.0, green: 0.996, blue: 0.988).opacity(0.92))
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(scheme == .dark
                                          ? Color.white.opacity(0.12)
                                          : Color.black.opacity(0.045),
                                          lineWidth: 0.8)
                    }
            }
        }
        .buttonStyle(.twQuiet)
        .accessibilityLabel("让 AI 帮你记，打开随身记忆录音")
    }

    /// 一周七天的日期条：今天黑底白字，练过的日子下面点一颗主题色小点。
    private var rockDateStrip: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today)
        let offset = (weekday + 5) % 7
        let monday = cal.date(byAdding: .day, value: -offset, to: today) ?? today
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
        let trained = Set(store.sessions.map { $0.date })
        let weekNames = ["一", "二", "三", "四", "五", "六", "日"]

        return HStack(spacing: 4) {
            ForEach(Array(days.enumerated()), id: \.offset) { idx, day in
                let isToday = cal.isDate(day, inSameDayAs: today)
                let key = DateFormatter.twDay.string(from: day)
                VStack(spacing: 3) {
                    Text(weekNames[idx])
                        .font(.tw(9, .medium))
                        .foregroundStyle(TWColor.ink3)
                    Text("\(cal.component(.day, from: day))")
                        .font(.tw(14, .bold, .rounded))
                        .foregroundStyle(isToday
                                         ? (scheme == .dark ? Color.black.opacity(0.86) : .white)
                                         : TWColor.ink)
                        .monospacedDigit()
                        .frame(width: 34, height: 34)
                        .background {
                            Circle()
                                .fill(isToday ? TWColor.ink : .clear)
                        }
                    Circle()
                        .fill(trained.contains(key) ? themeDot : .clear)
                        .frame(width: 4, height: 4)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
    }

    /// 段与段之间的细线：整页是一张卡，靠线分层而不是靠留白分块
    private var hairline: some View {
        Rectangle()
            .fill(TWColor.ink3.opacity(0.10))
            .frame(height: 0.6)
            .padding(.horizontal, 14)
    }

    /// 只有 HRV / 睡眠 / 训练记录里至少有一项时才出现，不编分数
    private var recoveryBar: some View {
        Group {
            if let r = TWRecovery.today(store) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(r.tint.opacity(0.16))
                            .frame(width: 34, height: 34)
                        Text("\(r.value)")
                            .font(.tw(13, .heavy))
                            .foregroundStyle(r.tint)
                            .monospacedDigit()
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("恢复度 · \(r.advice)")
                            .font(.tw(12.5, .semibold))
                            .foregroundStyle(TWColor.ink)
                        Text(r.reasons.prefix(2).joined(separator: "，"))
                            .font(.tw(10))
                            .foregroundStyle(TWColor.ink3)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("恢复度 \(r.value)，\(r.advice)")
            }
        }
    }

    /// 本周七天摆出来：练过的打勾，今天描一圈。
    /// 「这周练了几次、还差几次」是训练计划最需要的反馈，之前只能自己数。
    private var weekGridCard: some View {
        let cal = Calendar.current
        let today = Date()
        let weekday = cal.component(.weekday, from: today)
        let offset = (weekday + 5) % 7
        let monday = cal.date(byAdding: .day, value: -offset,
                              to: cal.startOfDay(for: today)) ?? today
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
        let doneDays = Set(store.sessions.map { $0.date })
        let done = days.filter { doneDays.contains(DateFormatter.twDay.string(from: $0)) }.count
        let goal = max(1, store.weeklyGoal)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.mint)
                Text("本周训练")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                GlassPill(text: done >= goal ? "达标 \(done)/\(goal)" : "\(done)/\(goal) 次",
                          tint: done >= goal ? TWColor.mint : TWColor.amber)
            }

            HStack(spacing: 7) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                    let key = DateFormatter.twDay.string(from: d)
                    let has = doneDays.contains(key)
                    let isToday = cal.isDateInToday(d)
                    VStack(spacing: 6) {
                        Text(["一", "二", "三", "四", "五", "六", "日"][i])
                            .font(.tw(10, isToday ? .bold : .semibold))
                            .foregroundStyle(isToday ? TWColor.ink : TWColor.ink3)
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(has ? TWColor.mint.opacity(0.82) : TWColor.glass(0.38))
                                .frame(height: 40)
                            if has {
                                Image(systemName: "checkmark")
                                    .font(.tw(13, .bold))
                                    .foregroundStyle(.white)
                            } else if isToday {
                                Circle()
                                    .strokeBorder(TWColor.mint.opacity(0.55), lineWidth: 1.5)
                                    .frame(width: 12, height: 12)
                            }
                        }
                        .overlay {
                            if isToday {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(TWColor.mint.opacity(0.75), lineWidth: 1.4)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            Text(done >= goal
                 ? "本周已经达标，剩下的当加练。"
                 : "还差 \(goal - done) 次，排一天 40 分钟就能补上。")
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)
        }
        .padding(14)
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            statCard(icon: "shoeprints.fill", title: "步数", value: "\(store.stepsForDisplay)", tint: TWColor.blue)
            statCard(icon: "heart.fill", title: "心率",
                     value: store.hr > 0 ? "\(store.hr)" : "—", tint: TWColor.coral)
            statCard(icon: "waveform.path.ecg", title: "HRV",
                     value: store.hrv > 0 ? "\(store.hrv)" : "—", tint: TWColor.mint)
        }
    }

    /// 参考片里的「今天的记录」：一屏把吃、喝、练、睡串起来，
    /// 不用来回翻四个页签才知道今天到底做过什么。
    private var todayRecordCard: some View {
        let key = DateFormatter.twDay.string(from: Date())
        let todaySets = store.sessionStart != nil
            ? store.sessionSets
            : (store.sessions.first(where: { $0.date == key })?.sets ?? 0)
        let sleepMin = store.watchSleepMin + store.manualSleepMin
        let latest = store.meals.last

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "text.book.closed.fill")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.purple)
                Text("今天的记录")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text(dayTitle)
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }

            HStack(spacing: 0) {
                recordStat("\(store.meals.count)", "餐", TWColor.amber)
                recordStat("\(store.waterML)", "ml 水", TWColor.blue)
                recordStat("\(todaySets)", "组", TWColor.purple)
                recordStat(sleepMin > 0 ? String(format: "%.1f", Double(sleepMin) / 60) : "—",
                           "小时睡", TWColor.violet)
            }

            if let m = latest {
                HStack(spacing: 8) {
                    Image(systemName: "fork.knife")
                        .font(.tw(11, .bold))
                        .foregroundStyle(TWColor.amber)
                        .frame(width: 24, height: 24)
                        .background { Circle().fill(TWColor.amber.opacity(0.12)) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.name)
                            .font(.tw(12.5, .semibold))
                            .foregroundStyle(TWColor.ink)
                            .lineLimit(1)
                        Text("\(Int(m.kcal)) kcal · 蛋白 \(String(format: "%.0f", m.protein))g")
                            .font(.tw(9.5))
                            .foregroundStyle(TWColor.ink3)
                    }
                    Spacer(minLength: 0)
                }
            } else {
                Text("今天还没记吃的。拍一张，或从最近吃过的里点一份。")
                    .font(.tw(11))
                    .foregroundStyle(TWColor.ink3)
            }

            HStack(spacing: 8) {
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.snappy(duration: 0.18)) { store.addWater() }
                } label: {
                    Label("+1 杯水", systemImage: "drop.fill")
                        .font(.tw(11, .bold))
                        .foregroundStyle(TWColor.blue)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background { Capsule().fill(TWColor.blue.opacity(0.12)) }
                }
                .buttonStyle(.twQuiet)

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    NotificationCenter.default.post(name: .twShortcut, object: "tw.shortcut.photo")
                } label: {
                    Label("拍餐", systemImage: "camera.fill")
                        .font(.tw(11, .bold))
                        .foregroundStyle(TWColor.amber)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background { Capsule().fill(TWColor.amber.opacity(0.12)) }
                }
                .buttonStyle(.twQuiet)

                Spacer(minLength: 0)

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    NotificationCenter.default.post(name: .twShortcut, object: "memory")
                } label: {
                    HStack(spacing: 3) {
                        Text("看复盘")
                        Image(systemName: "chevron.right")
                            .font(.tw(8, .bold))
                    }
                    .font(.tw(11, .semibold))
                    .foregroundStyle(TWColor.ink3)
                }
                .buttonStyle(.twQuiet)
            }
        }
        .padding(13)
    }

    private var dayTitle: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: Date())
    }

    private func recordStat(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.tw(16, .heavy, .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.tw(8.5, .semibold))
                .foregroundStyle(TWColor.ink3)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var recentLogs: [DayLog] {
        Array(store.logs.suffix(7))
    }

    private var dayLabels: [String] {
        recentLogs.map { log in
            let p = log.id.split(separator: "-")
            if p.count == 3 { return "\(p[1])/\(p[2])" }
            return log.id
        }
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            TrendChart(title: "步数 · 最近 7 天",
                       values: recentLogs.map { Double($0.steps) },
                       labels: dayLabels,
                       tint: TWColor.blue,
                       unit: "步")
            TrendChart(title: "心率 · 最近 7 天",
                       values: recentLogs.map { Double($0.hr) },
                       labels: dayLabels,
                       tint: TWColor.coral,
                       unit: "bpm")
        }
        .padding(16)
    }

    private func statCard(icon: String, title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(TWFont.caption.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(TWFont.caption.weight(.semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            Text(value)
                .font(TWFont.headline.weight(.heavy))
                .foregroundStyle(TWColor.ink)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .twGlass(radius: 17)
    }

    private var weekCount: Int {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: Date())) ?? Date()
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let since = f.string(from: start)
        return store.sessions.filter { $0.date >= since }.count
    }

    private var recommendationStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.tw(10, .bold))
                    .foregroundStyle(TWColor.pink)
                Text("今天推荐")
                    .font(.tw(10.5, .bold))
                    .foregroundStyle(TWColor.ink3)
                Spacer(minLength: 0)
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) { homePickOffset += 3 }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.tw(10, .semibold))
                        .foregroundStyle(TWColor.ink3)
                        .frame(width: 24, height: 20)
                }
                .buttonStyle(.twQuiet)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(homePicks) { pick in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onOpenMove(pick.move.name)
                        } label: {
                            HStack(spacing: 6) {
                                MoveFigure(name: pick.move.name, size: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(pick.move.name)
                                        .font(TWFont.micro.weight(.bold))
                                        .foregroundStyle(TWColor.ink)
                                        .lineLimit(1)
                                    Text(pick.reason)
                                        .font(.tw(9, .medium))
                                        .foregroundStyle(TWColor.ink3)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 5)
                            .background {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(TWColor.glass(0.45))
                            }
                        }
                        .buttonStyle(.twQuiet)
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private var todayTrainCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("今日训练")
                    .font(.tw(14.5, .semibold))
                    .foregroundStyle(TWColor.ink2)
                Spacer()
                GlassPill(text: "本周 \(weekCount) 次", tint: TWColor.mint)
            }

            Text(todayPlanLine)
                .font(.tw(11.5, .regular))
                .foregroundStyle(TWColor.ink3)

            if !homePicks.isEmpty {
                recommendationStrip
            }

            if store.sessionStart != nil {
                HStack(spacing: 8) {
                    Circle()
                        .fill(TWColor.purple)
                        .frame(width: 7, height: 7)
                    Text("正在练：\(store.sessionMoves.first ?? "")\(store.sessionMoves.count > 1 ? " 等" : "")")
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(TWColor.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("已 \(store.sessionSets) 组")
                        .font(TWFont.caption.weight(.bold))
                        .foregroundStyle(TWColor.purple)
                }
            } else if let hint = store.nextDayHint {
                HStack(spacing: 8) {
                    Text(hint.day)
                        .font(.tw(20, .heavy))
                        .foregroundStyle(TWColor.ink)
                    Text(hint.plan)
                        .font(TWFont.caption.weight(.medium))
                        .foregroundStyle(TWColor.ink3)
                    Spacer(minLength: 0)
                    if let last = store.sessions.first {
                        Text("上次 \(shortDay(last.date))")
                            .font(.tw(11.5, .semibold))
                            .foregroundStyle(TWColor.ink3)
                    }
                }
            } else {
                Text("还没有训练记录。挑一套方案，从今天开始。")
                    .font(.tw(13))
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onOpenFlow()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "dumbbell.fill")
                        .font(.tw(13, .bold))
                    Text(store.sessionStart != nil ? "回到训练" : "去训练")
                        .font(.tw(14.5, .bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(14)
    }

    // MARK: - 本周七天

    private var weekCells: [TodayWeekCell] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let wd = cal.component(.weekday, from: today)   // 1 = 周日
        let back = (wd + 5) % 7                          // 周一为一周第一天
        let monday = cal.date(byAdding: .day, value: -back, to: today) ?? today
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let labels = ["一", "二", "三", "四", "五", "六", "日"]
        var out: [TodayWeekCell] = []
        for i in 0..<7 {
            let d = cal.date(byAdding: .day, value: i, to: monday) ?? monday
            let key = f.string(from: d)
            out.append(TodayWeekCell(label: labels[i],
                                     day: cal.component(.day, from: d),
                                     trained: store.sessions.contains { $0.date == key },
                                     isToday: cal.isDateInToday(d)))
        }
        return out
    }

    private var todayPlanLine: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let key = f.string(from: Date())
        if let s = store.sessions.first(where: { $0.date == key }) {
            return "今天练过了：\(s.day) · \(s.sets) 组"
        }
        if store.sessionStart != nil {
            return "正在练：\(store.sessionMoves.first ?? "")"
        }
        if let train = store.todayIsTrainingDay, train == false {
            return "今天排的是休息日 · 想练也能直接开"
        }
        if let hint = store.nextDayHint {
            return "今天该练：\(hint.day)（\(hint.plan)）"
        }
        return "本周目标 3 次，练一次就点亮一格"
    }

    private func weekPill(_ c: TodayWeekCell) -> some View {
        VStack(spacing: 3) {
            Text(c.label)
                .font(.tw(10, .semibold))
                .foregroundStyle(c.isToday ? TWColor.purple : TWColor.ink3)
            ZStack {
                Circle()
                    .fill(c.trained ? TWColor.mint : TWColor.ink3.opacity(0.08))
                    .frame(width: 30, height: 30)
                if c.isToday {
                    Circle()
                        .strokeBorder(TWColor.purple, lineWidth: 1.6)
                        .frame(width: 30, height: 30)
                }
                if c.trained {
                    Image(systemName: "checkmark")
                        .font(TWFont.micro.weight(.bold))
                        .foregroundStyle(.white)
                } else {
                    Text("\(c.day)")
                        .font(.tw(11, c.isToday ? .heavy : .medium))
                        .foregroundStyle(c.isToday ? TWColor.purple : TWColor.ink3)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel(c.label + " 周" + (c.trained ? "已训练" : "未训练"))
    }

    private func shortDay(_ raw: String) -> String {
        let p = raw.split(separator: "-")
        return p.count == 3 ? "\(p[1])/\(p[2])" : raw
    }

    /// 今天的第一条记忆：不抢训练卡，但让人一眼看到“手表在录”。
    private var memoryQuick: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle()
                    .fill(TWColor.mint.opacity(0.12))
                    .frame(width: 30, height: 30)
                Image(systemName: memory.today.totalSeconds > 0 ? "waveform" : "mic.fill")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.mint)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text("随身记忆")
                        .font(TWFont.micro.weight(.semibold))
                        .foregroundStyle(TWColor.ink3)
                    Circle()
                        .fill(phone.watchMemoryRecording ? TWColor.coral : TWColor.mint)
                        .frame(width: 5, height: 5)
                }
                Text(memory.today.totalSeconds > 0
                     ? "今天 \(memory.today.effectiveText) · \(memory.today.segments.count) 段"
                     : "今天还没录 · 抬腕就能开始")
                    .font(.tw(13.5, .bold))
                    .foregroundStyle(TWColor.ink)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showMemoryRecorder = true
            } label: {
                Image(systemName: "mic.fill")
                    .font(.tw(12, .semibold))
                    .foregroundStyle(TWColor.mint)
                    .frame(width: 31, height: 31)
                    .background { Circle().fill(TWColor.mint.opacity(0.11)) }
            }
            .buttonStyle(.twQuiet)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                NotificationCenter.default.post(name: .twShortcut, object: "memory")
            } label: {
                HStack(spacing: 3) {
                    Text("打开")
                        .font(.tw(12, .bold))
                    Image(systemName: "chevron.right")
                        .font(.tw(8, .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background { Capsule().fill(LinearGradient(colors: [TWColor.mint, TWColor.mintSoft], startPoint: .leading, endPoint: .trailing)) }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var waterQuick: some View {        HStack(spacing: 11) {
            Image(systemName: "drop.fill")
                .font(.tw(13, .semibold))
                .foregroundStyle(TWColor.blue)
                .frame(width: 30, height: 30)
                .background { Circle().fill(TWColor.blue.opacity(0.12)) }

            VStack(alignment: .leading, spacing: 2) {
                Text("饮水")
                    .font(TWFont.micro.weight(.semibold))
                    .foregroundStyle(TWColor.ink3)
                Text("\(store.waterML) ml / \(store.waterTargetML) ml")
                    .font(.tw(13.5, .bold))
                    .foregroundStyle(TWColor.ink)
                    .contentTransition(.numericText())
            }

            Spacer(minLength: 0)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showWaterLog = true
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.blue)
                    .frame(width: 32, height: 32)
                    .background { Circle().fill(TWColor.blue.opacity(0.12)) }
            }
            .buttonStyle(.twQuiet)

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(.snappy(duration: 0.18)) { store.addWater() }
            } label: {
                Text("+1 杯")
                    .font(.tw(13, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 8)
                    .background {
                        Capsule().fill(LinearGradient(colors: [TWColor.blue, TWColor.mint],
                                                      startPoint: .leading, endPoint: .trailing))
                    }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var todayTip: (String, String, String, Color) {
        let hour = Calendar.current.component(.hour, from: Date())

        if store.sessionStart != nil {
            return ("训练中", "组间别拖太久，90 秒左右回来，全程保持呼吸。", "dumbbell.fill", TWColor.purple)
        }
        if store.hr > 0, store.restingHR > 0, store.hr > store.restingHR + 30 {
            return ("心率偏高", "静息比平时高 30 以上，今天别上强度，散步或拉伸即可。", "heart.fill", TWColor.coral)
        }
        if hour >= 22 {
            return ("该睡了", "睡眠是恢复的第一步，睡够了明天练才不白练。", "moon.fill", TWColor.blue)
        }
        if store.waterCups < 3, hour >= 12 {
            return ("水喝少了", "今天才 \(store.waterML) ml，先来一杯再练。", "drop.fill", TWColor.blue)
        }
        if let hint = store.nextDayHint {
            return ("今天该练", "\(hint.plan) · \(hint.day)，先热身 5 分钟再上重量。", "figure.strengthtraining.traditional", TWColor.mint)
        }
        return ("保持节奏", "今天没安排也没关系，走够步数、吃够蛋白就是在进步。", "leaf.fill", TWColor.mint)
    }

    private var tipCard: some View {
        let tip = todayTip
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: tip.2)
                .font(TWFont.body.weight(.semibold))
                .foregroundStyle(tip.3)
                .frame(width: 30, height: 30)
                .background {
                    Circle().fill(tip.3.opacity(0.14))
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(tip.0)
                    .font(.tw(13.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Text(tip.1)
                    .font(.tw(12.5))
                    .foregroundStyle(TWColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
    }

    /// 首页顶部情绪卡：粉边描线，一眼看到此刻状态和最近一次打卡。
    private var moodHeroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("你此刻情绪怎样？")
                        .font(.tw(15, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text("停一秒，看看此刻的自己")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 4)
                Text(moodLabel)
                    .font(.tw(11, .semibold))
                    .foregroundStyle(TWColor.pink)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background { Capsule().fill(TWColor.pink.opacity(0.12)) }
            }

            HStack(spacing: 6) {
                ForEach(moods) { m in
                    MoodChip(
                        option: m,
                        selected: store.mood == m.id,
                        onTap: {
                            store.setMood(m.id)
                            moodLog = TWMoodLog.record(m.id)
                        }
                    )
                }
            }

            if let latest = moodRecent {
                HStack(spacing: 5) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.tw(9.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                    Text("最近记录 · \(latest.day) \(latest.emoji) \(latest.name)")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                    Spacer(minLength: 0)
                    if moodLog.count > 1 {
                        Text("已记 \(moodLog.count) 天")
                            .font(.tw(10.5, .semibold))
                            .foregroundStyle(TWColor.pink.opacity(0.9))
                    }
                }
            } else {
                Text("点一个表情就算记下，以后能回看每天的情绪")
                    .font(.tw(10.5))
                    .foregroundStyle(TWColor.ink3)
            }
        }
        .padding(13)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(scheme == .dark
                      ? Color.white.opacity(0.055)
                      : Color(red: 1.0, green: 0.985, blue: 0.99).opacity(0.94))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(TWColor.pink.opacity(0.42), lineWidth: 1.1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("moodHeroCard")
    }

    /// 最近一条情绪打卡：优先今天，其次按日期倒序。
    private var moodRecent: (day: String, emoji: String, name: String)? {
        let today = DateFormatter.twDay.string(from: Date())
        let key: String
        if moodLog[today] != nil {
            key = today
        } else if let latest = moodLog.keys.sorted(by: >).first {
            key = latest
        } else {
            return nil
        }
        let id = moodLog[key] ?? store.mood
        let opt = moods.first(where: { $0.id == id }) ?? moods[0]
        let label: String
        if key == today {
            label = "今天"
        } else if let d = DateFormatter.twDay.date(from: key) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "M月d日"
            label = f.string(from: d)
        } else {
            label = key
        }
        return (label, opt.emoji, opt.name)
    }

    private var moods: [MoodOption] {
        [
            MoodOption(id: "win",   name: "充沛", emoji: "😄"),
            MoodOption(id: "calm",  name: "平静", emoji: "😌"),
            MoodOption(id: "ok",    name: "还行", emoji: "🙂"),
            MoodOption(id: "tired", name: "疲惫", emoji: "🥲"),
            MoodOption(id: "sleep", name: "缺觉", emoji: "😴")
        ]
    }

    private var moodLabel: String {
        switch store.mood {
        case "win":   return "状态很好"
        case "tired": return "该减量了"
        case "sleep": return "优先补觉"
        case "calm":  return "平静 · 刚沉思过"
        default:      return "保持节奏"
        }
    }
}

struct MoodOption: Identifiable {
    let id: String
    var name: String
    var emoji: String
}

struct MoodChip: View {
    let option: MoodOption
    let selected: Bool
    let onTap: () -> Void

    private var fill: Color {
        selected ? TWColor.glass(0.85) : TWColor.glass(0.32)
    }

    private var stroke: Color {
        selected ? TWColor.purple.opacity(0.35) : TWColor.glass(0.5)
    }

    private var labelColor: Color {
        selected ? TWColor.ink : TWColor.ink3
    }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.snappy(duration: 0.26)) { onTap() }
        } label: {
            VStack(spacing: 4) {
                Text(option.emoji)
                    .font(.tw(23))
                Text(option.name)
                    .font(TWFont.micro.weight(.medium))
                    .foregroundStyle(labelColor)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 0.7)
            }
        }
        .buttonStyle(.twQuiet)
        .accessibilityLabel("\(option.name)情绪")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("moodChip-\(option.id)")
    }
}

/// 每天的情绪打卡存储（独立于 Store，轻量读写 UserDefaults）。
enum TWMoodLog {
    static let key = "tw.mood.log.v1"

    static func load() -> [String: String] {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
    }

    @discardableResult
    static func record(_ mood: String, day: String = DateFormatter.twDay.string(from: Date())) -> [String: String] {
        var log = load()
        log[day] = mood
        if log.count > 90 {
            let keep = log.keys.sorted(by: >).prefix(90)
            log = log.filter { keep.contains($0.key) }
        }
        UserDefaults.standard.set(log, forKey: key)
        return log
    }
}

/// 点四环弹出来：每个数从哪来，说清楚，不做模糊表述。
struct RingInfoSheet: View {
    @EnvironmentObject var store: TWStore
    @EnvironmentObject var live: TWLive
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AuroraBG()
            VStack(spacing: 14) {
                Capsule()
                    .fill(TWColor.ink3.opacity(0.4))
                    .frame(width: 34, height: 4)
                    .padding(.top, 9)

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("这四个环怎么算的")
                            .font(.tw(20, .heavy))
                            .foregroundStyle(TWColor.ink)
                        Text("每个数都能追到来源，没有一项是编的")
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink3)
                    }
                    Spacer(minLength: 0)
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(TWFont.caption.weight(.bold))
                            .foregroundStyle(TWColor.ink2)
                            .frame(width: 32, height: 32)
                            .background { Circle().fill(TWColor.glass(0.55)) }
                    }
                    .buttonStyle(.twQuiet)
                }

                infoRow(tint: TWColor.purple, title: "活动",
                        value: "\(Int(store.moveKcal)) / \(Int(store.moveTarget)) kcal",
                        detail: "吃进去的每 1000 kcal 记 60 的活动；每记一组训练再加 22 kcal。")
                infoRow(tint: TWColor.pink, title: "锻炼",
                        value: "\(Int(store.exerciseMin)) / \(Int(store.exerciseTarget)) 分钟",
                        detail: "每记一组约 2.5 分钟；手表回传的锻炼分钟也会并进来。")
                infoRow(tint: TWColor.mint, title: "站立",
                        value: "\(Int(store.standHours)) / \(Int(store.standTarget)) 小时",
                        detail: "每记一组加 0.15 小时；主体来自手表回传的站立小时，iPhone 自己测不了。")
                infoRow(tint: TWColor.amber, title: "HRV",
                        value: "\(store.hrv) ms",
                        detail: "指尖测量或快捷指令回传的最新值，不会拿心率去推。")

                Text("环没满只是还没到目标。某项是 0 就代表今天确实没这个数据，这里不做估算。")
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink3)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private func infoRow(tint: Color, title: String, value: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Circle()
                .fill(tint)
                .frame(width: 9, height: 9)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(title)
                        .font(.tw(13.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text(value)
                        .font(TWFont.caption)
                        .foregroundStyle(TWColor.ink2)
                        .monospacedDigit()
                }
                Text(detail)
                    .font(TWFont.micro)
                    .foregroundStyle(TWColor.ink3)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(TWColor.glass(0.46))
        }
    }
}

struct TodayWeekCell {
    let label: String
    let day: Int
    let trained: Bool
    let isToday: Bool
}
