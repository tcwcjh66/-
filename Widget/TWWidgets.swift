import WidgetKit
import SwiftUI

@main
struct TWWidgetBundle: WidgetBundle {
    @WidgetBundleBuilder
    var body: some Widget {
        TWEntryWidget()
        TWTodayWidget()
        TWDayLiveWidget()
        TWRestLiveWidget()
        TWWaterWidget()
        TWTrainWidget()
        TWStandByWidget()
        if #available(iOS 18.0, *) {
            TWControlWater()
            TWControlTrain()
        }
    }
}

// MARK: - 今日推荐 / 周进度

/// 主 App 通过 App Group 写快照；免费签名读不到时自动显示入口，不编数字。
struct TWTodayEntry: TimelineEntry {
    let date: Date
    let snap: TWWidgetSnapshot?
}

struct TWTodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TWTodayEntry {
        TWTodayEntry(date: Date(), snap: TWWidgetSnapshot(picks: ["杠铃平板卧推", "高位下拉", "杠铃深蹲"],
                                                          weekSets: 9, weekTarget: 14,
                                                          updated: Date().timeIntervalSince1970,
                                                          goalDone: 2, goalTotal: 4,
                                                          steps: 1689, waterML: 1550,
                                                          waterCups: 6, waterTarget: 8,
                                                          waterTargetML: 2000))
    }

    func getSnapshot(in context: Context, completion: @escaping (TWTodayEntry) -> Void) {
        completion(TWTodayEntry(date: Date(), snap: TWWidgetStore.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TWTodayEntry>) -> Void) {
        let entry = TWTodayEntry(date: Date(), snap: TWWidgetStore.read())
        completion(Timeline(entries: [entry],
                            policy: .after(Date().addingTimeInterval(20 * 60))))
    }
}

struct TWTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TWToday", provider: TWTodayProvider()) { entry in
            TWTodayView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(red: 0.16, green: 0.10, blue: 0.32),
                                            Color(red: 0.35, green: 0.16, blue: 0.44),
                                            Color(red: 0.12, green: 0.20, blue: 0.28)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
        }
        .configurationDisplayName("今日目标")
        .description("今日目标完成度、步数与饮水，一键 +300ml。")
        .supportedFamilies([.systemSmall, .systemMedium,
                            .accessoryRectangular, .accessoryInline])
    }
}

struct TWTodayView: View {
    let entry: TWTodayEntry
    @Environment(\.widgetFamily) private var family

    private var picks: [String] { entry.snap?.picks ?? [] }
    private var weekText: String {
        guard let s = entry.snap, s.weekTarget > 0 else { return "打开 App 记录" }
        return "本周 \(s.weekSets)/\(s.weekTarget) 组"
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            if let first = picks.first {
                Label("今日 \(first) · \(weekText)", systemImage: "bolt.heart.fill")
            } else {
                Label("打开 Persist 看今日推荐", systemImage: "bolt.heart.fill")
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(picks.first ?? "今日推荐")
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
                Text(weekText)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            if let snap = entry.snap, let total = snap.goalTotal, total > 0 {
                goalView(snap, total: total)
            } else {
                picksView
            }
        }
    }

    /// 今日目标：50% 环 + 2/4 项 + 步数 / 饮水，带一键 +300ml。
    private func goalView(_ snap: TWWidgetSnapshot, total: Int) -> some View {
        let pct = snap.goalPct
        let done = snap.goalDone ?? 0
        let steps = snap.steps ?? 0
        let water = snap.waterML ?? 0
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Image(systemName: "target")
                    .font(.system(size: 11, weight: .bold))
                Text("今日目标")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                Spacer(minLength: 0)
                Text(entry.date, format: .dateTime.month(.defaultDigits).day())
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .foregroundStyle(.white)

            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.16), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: max(0.02, pct))
                        .stroke(LinearGradient(colors: [Color(red: 0.98, green: 0.50, blue: 0.68),
                                                        Color(red: 0.62, green: 0.45, blue: 1.0)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int((pct * 100).rounded()))%")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                }
                .frame(width: 54, height: 54)

                VStack(alignment: .leading, spacing: 3) {
                    Text("\(done)/\(total) 项")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    HStack(spacing: 4) {
                        Image(systemName: "shoeprints.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text("步数 \(steps.formatted())")
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(.white.opacity(0.82))
                    HStack(spacing: 4) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(red: 0.55, green: 0.85, blue: 1.0))
                        Text("饮水 \(water) ml")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.82))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 1)
                        Link(destination: URL(string: "twfit://water?ml=300")!) {
                            Text("+300ml")
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .frame(height: 20)
                                .background {
                                    Capsule().fill(LinearGradient(colors: [Color(red: 0.25, green: 0.55, blue: 1.0),
                                                                           Color(red: 0.30, green: 0.85, blue: 0.75)],
                                                                  startPoint: .leading, endPoint: .trailing))
                                }
                        }
                    }
                }
            }

            if family == .systemMedium {
                Text("今天练：" + (picks.isEmpty ? "打开 App 生成推荐" : picks.prefix(3).joined(separator: " · ")))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(4)
        .widgetURL(URL(string: "twfit://today"))
    }

    /// 老快照 / 无 App Group 时退回原来看板：今日推荐三动作 + 本周组数。
    private var picksView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "bolt.heart.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text("今天练什么")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                    Spacer(minLength: 0)
                    Text(entry.date, format: .dateTime.month(.defaultDigits).day())
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .foregroundStyle(.white)

                if picks.isEmpty {
                    Spacer(minLength: 0)
                    Text("打开 App 生成今日推荐")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                    Text("按周容量缺口、恢复度和器械自动挑 3 个动作。")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.45))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(Array(picks.prefix(3).enumerated()), id: \.offset) { i, name in
                            HStack(spacing: 6) {
                                Text("\(i + 1)")
                                    .font(.system(size: 8, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.55))
                                    .frame(width: 13, height: 13)
                                    .background { Circle().fill(.white.opacity(0.12)) }
                                Text(name)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: 4) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.14))
                            Capsule()
                                .fill(LinearGradient(colors: [Color(red: 0.98, green: 0.50, blue: 0.68),
                                                              Color(red: 0.62, green: 0.45, blue: 1.0)],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: geo.size.width * (entry.snap?.weekPct ?? 0))
                        }
                    }
                    .frame(height: 5)
                    Text(weekText)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(4)
            .widgetURL(URL(string: "twfit://lib"))
    }
}

// MARK: - 桌面 / 锁屏入口

/// 免费签名拿不到 App Group，Widget 读不到主 App 的 UserDefaults。
/// 所以这里不编数字，只做入口和快捷格子：点哪进哪。
struct TWEntryEntry: TimelineEntry {
    let date: Date
}

struct TWEntryProvider: TimelineProvider {
    func placeholder(in context: Context) -> TWEntryEntry { TWEntryEntry(date: Date()) }

    func getSnapshot(in context: Context, completion: @escaping (TWEntryEntry) -> Void) {
        completion(TWEntryEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TWEntryEntry>) -> Void) {
        completion(Timeline(entries: [TWEntryEntry(date: Date())], policy: .never))
    }
}

struct TWEntryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TWEntry", provider: TWEntryProvider()) { entry in
            TWEntryView(date: entry.date)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [Color(red: 0.42, green: 0.30, blue: 0.88),
                                 Color(red: 0.18, green: 0.36, blue: 0.62),
                                 Color(red: 0.10, green: 0.16, blue: 0.30)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName("Persist")
        .description("快捷入口：+250 / +300 ml 记水，拍餐、开练、记体重。")
        .supportedFamilies([.systemSmall, .systemMedium,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct TWEntryView: View {
    let date: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "bolt.heart.fill")
                    .font(.system(size: 17, weight: .bold))
            }
        case .accessoryRectangular:
            HStack(spacing: 8) {
                Image(systemName: "bolt.heart.fill")
                    .font(.system(size: 16, weight: .bold))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Persist").font(.system(size: 13, weight: .bold))
                    Text("点开记今天").font(.system(size: 10))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Label("Persist · 记今天", systemImage: "bolt.heart.fill")

        case .systemMedium:
            mediumView
        default:
            smallView
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "bolt.heart.fill")
                    .font(.system(size: 12, weight: .bold))
                Text("Persist")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(.white)

            Spacer(minLength: 0)

            Text("点一下补水")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)

            HStack(spacing: 6) {
                quickWater(250)
                quickWater(300)
            }

            Text("+250 / +300 ml · 也可点开记今天")
                .font(.system(size: 8.5))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(4)
        .widgetURL(URL(string: "twfit://today"))
    }

    /// 有 App Group 时原地记水不打开 App；免费签名自动退回深链入口。
    private func quickWater(_ ml: Int) -> some View {
        Group {
            if TWWidgetStore.isShared {
                Button(intent: QuickWaterIntent(ml: ml)) { quickWaterLabel(ml) }
                    .buttonStyle(.plain)
            } else {
                Link(destination: URL(string: "twfit://water?ml=\(ml)")!) { quickWaterLabel(ml) }
            }
        }
        .accessibilityLabel("饮水加 \(ml) 毫升")
    }

    private func quickWaterLabel(_ ml: Int) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "drop.fill")
                .font(.system(size: 9, weight: .bold))
            Text("+\(ml)")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
            Text("ml")
                .font(.system(size: 7.5, weight: .bold))
                .opacity(0.8)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .background {
            Capsule().fill(LinearGradient(colors: [Color(red: 0.25, green: 0.55, blue: 1.0),
                                                   Color(red: 0.30, green: 0.85, blue: 0.75)],
                                          startPoint: .leading, endPoint: .trailing))
        }
    }

    private var mediumView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "bolt.heart.fill")
                    .font(.system(size: 11, weight: .bold))
                Text("Persist")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                Spacer(minLength: 0)
                Text(date, format: .dateTime.month(.defaultDigits).day())
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .foregroundStyle(.white)

            HStack(spacing: 7) {
                waterTile(250)
                waterTile(300)
            }

            HStack(spacing: 7) {
                tile("拍餐", "camera.fill", "twfit://meal")
                tile("开练", "figure.strengthtraining.traditional", "twfit://train?start=1")
                tile("体重", "scalemass.fill", "twfit://weight")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(4)
    }

    private func waterTile(_ ml: Int) -> some View {
        Group {
            if TWWidgetStore.isShared {
                Button(intent: QuickWaterIntent(ml: ml)) { waterTileLabel(ml) }
                    .buttonStyle(.plain)
            } else {
                Link(destination: URL(string: "twfit://water?ml=\(ml)")!) { waterTileLabel(ml) }
            }
        }
        .accessibilityLabel("饮水加 \(ml) 毫升")
    }

    private func waterTileLabel(_ ml: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "drop.fill")
                .font(.system(size: 12, weight: .bold))
            Text("+\(ml) ml")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 34)
        .background {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.52, blue: 0.98),
                                              Color(red: 0.22, green: 0.78, blue: 0.74)],
                                     startPoint: .leading, endPoint: .trailing))
        }
    }

    private func tile(_ title: String, _ icon: String, _ link: String) -> some View {
        Link(destination: URL(string: link)!) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(.white.opacity(0.16))
            }
        }
    }
}

// MARK: - 锁屏快捷：记水 / 开练

/// 没法读主 App 数据（免费签名没有 App Group），所以这里不显示数字，
/// 只把最常点的两个动作摆到锁屏上，一点就到位。
struct TWQuickEntry: TimelineEntry { let date: Date }

struct TWQuickProvider: TimelineProvider {
    func placeholder(in context: Context) -> TWQuickEntry { TWQuickEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (TWQuickEntry) -> Void) {
        completion(TWQuickEntry(date: Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TWQuickEntry>) -> Void) {
        completion(Timeline(entries: [TWQuickEntry(date: Date())], policy: .never))
    }
}

struct TWWaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TWWaterQuick", provider: TWQuickProvider()) { _ in
            TWWaterQuickView()
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(red: 0.24, green: 0.55, blue: 0.98),
                                            Color(red: 0.20, green: 0.75, blue: 0.72)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
        }
        .configurationDisplayName("记水 +250 / +300")
        .description("锁屏或桌面一点，直接补 250 或 300 ml。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall])
    }
}

private struct TWWaterQuickView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .accessoryCircular {
            Link(destination: URL(string: "twfit://water?ml=300")!) {
                VStack(spacing: 1) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text("+300")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            HStack(spacing: 7) {
                waterLink(250)
                waterLink(300)
            }
            .padding(8)
        }
    }

    private func waterLink(_ ml: Int) -> some View {
        Link(destination: URL(string: "twfit://water?ml=\(ml)")!) {
            VStack(spacing: 3) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 17, weight: .bold))
                Text("+\(ml)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                Text("ml")
                    .font(.system(size: 8, weight: .semibold))
                    .opacity(0.7)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(.white.opacity(0.16))
            }
        }
    }
}

struct TWTrainWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TWTrainQuick", provider: TWQuickProvider()) { _ in
            Link(destination: URL(string: "twfit://train?start=1")!) {
                VStack(spacing: 3) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 19, weight: .bold))
                    Text("开练")
                        .font(.system(size: 10, weight: .semibold))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 0.56, green: 0.34, blue: 0.95),
                                        Color(red: 0.95, green: 0.35, blue: 0.48)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .configurationDisplayName("开始训练")
        .description("按今天的计划直接开练。")
        .supportedFamilies([.accessoryCircular, .systemSmall])
    }
}

/// 待机模式：手机横放充电时摆一块大字时间 + 今天练什么；有快照时直接显示推荐与补水。
struct TWStandByWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TWStandBy", provider: TWTodayProvider()) { entry in
            TWStandByView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(red: 0.10, green: 0.09, blue: 0.22),
                                            Color(red: 0.34, green: 0.16, blue: 0.42)],
                                   startPoint: .top, endPoint: .bottom)
                }
        }
        .configurationDisplayName("待机 · 今日训练")
        .description("横放充电时显示时间、今日推荐和快捷补水。")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

private struct TWStandByView: View {
    let entry: TWTodayEntry

    private var snap: TWWidgetSnapshot? { entry.snap }
    private var picks: [String] { snap?.picks ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(entry.date, style: .time)
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                if let s = snap, let ml = s.waterML, let target = s.waterTargetML, target > 0 {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(ml) / \(target) ml")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                        Text("今日饮水")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .foregroundStyle(.white)
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 13, weight: .bold))
                Text(picks.isEmpty ? "今天练了就记一笔" : "今天练：" + picks.prefix(3).joined(separator: " · "))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white.opacity(0.78))

            if snap != nil {
                HStack(spacing: 7) {
                    standByWater(250)
                    standByWater(300)
                    Link(destination: URL(string: "twfit://train?start=1")!) {
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
                            Text("开练").font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 27)
                        .background { RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.16)) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(4)
        .widgetURL(URL(string: "twfit://today"))
    }

    private func standByWater(_ ml: Int) -> some View {
        Group {
            if TWWidgetStore.isShared {
                Button(intent: QuickWaterIntent(ml: ml)) { standByWaterLabel(ml) }
                    .buttonStyle(.plain)
            } else {
                Link(destination: URL(string: "twfit://water?ml=\(ml)")!) { standByWaterLabel(ml) }
            }
        }
        .accessibilityLabel("饮水加 \(ml) 毫升")
    }

    private func standByWaterLabel(_ ml: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "drop.fill").font(.system(size: 10, weight: .bold))
            Text("+\(ml) ml").font(.system(size: 10, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 27)
        .background {
            RoundedRectangle(cornerRadius: 9)
                .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.52, blue: 0.98),
                                              Color(red: 0.22, green: 0.78, blue: 0.74)],
                                     startPoint: .leading, endPoint: .trailing))
        }
    }
}

// MARK: - iOS 18 控制中心

@available(iOS 18.0, *)
struct TWControlWater: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "TWControlWater") {
            ControlWidgetButton(action: OpenPersistIntent(route: "water?ml=250")) {
                Label("记水 250 ml", systemImage: "drop.fill")
            }
        }
        .displayName("记水 250 ml")
        .description("打开 Persist 并记 250 毫升水。")
    }
}

@available(iOS 18.0, *)
struct TWControlTrain: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "TWControlTrain") {
            ControlWidgetButton(action: OpenPersistIntent(route: "train?start=1")) {
                Label("开练", systemImage: "figure.strengthtraining.traditional")
            }
        }
        .displayName("开始训练")
        .description("打开 Persist 并按今天的计划开始训练。")
    }
}

// MARK: - 训练实况

/// 休息卡上的「下一个」文案：有上次重量就带上，不用点开就知道下一组该上多少
private func twRestNextLine(_ s: TWRestAttributes.ContentState, empty: String = "歇够了继续") -> String {
    guard !s.next.isEmpty else { return empty }
    if let kg = s.nextKg, kg > 0 {
        return "下一个：\(s.next) · \(Int(kg.rounded()))kg"
    }
    return "下一个：\(s.next)"
}

/// 训练卡上的主文案：动作 + 重量 + 第几组。
/// 没有动作名（老版本写进来的状态）就退回「已完成 x/y 组」，不留空行。
private func twTrainingLine(_ s: TWRestAttributes.ContentState) -> String {
    let head: String
    if let m = s.moveNow, !m.isEmpty {
        if let kg = s.kgNow, kg > 0 {
            head = "\(m) · \(Int(kg.rounded()))kg"
        } else {
            head = m
        }
    } else if s.planTotal > 0, s.planDone > 0 {
        head = "已完成 \(s.planDone)/\(s.planTotal) 组"
    } else {
        head = "记完一组自动更新"
    }
    return "\(head) · 第 \(max(1, s.setNo)) 组"
}

struct TWRestLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TWRestAttributes.self) { context in
            let resting = context.state.phase == "rest"
            HStack(spacing: 14) {
                Image(systemName: resting ? "timer" : "figure.strengthtraining.traditional")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background { Circle().fill(.white.opacity(0.16)) }

                VStack(alignment: .leading, spacing: 3) {
                    Text(resting
                         ? (context.state.move.isEmpty ? "组间休息" : "\(context.state.move) 之后")
                         : (context.attributes.plan.isEmpty ? "训练进行中" : "\(context.attributes.plan) · 训练中"))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                    Text(resting
                         ? twRestNextLine(context.state)
                         : twTrainingLine(context.state))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                if resting {
                    Text(timerInterval: Date.now...context.state.endAt, countsDown: true)
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(width: 78, alignment: .trailing)
                } else {
                    Text("第 \(max(1, context.state.setNo)) 组")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 78, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .activityBackgroundTint(Color(red: 0.16, green: 0.13, blue: 0.32))
            // 点锁屏实况卡直接回到训练页；休息结束不用先找 App 图标
            .widgetURL(URL(string: "twfit://train"))
        } dynamicIsland: { context in
            let resting = context.state.phase == "rest"
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(resting ? (context.state.move.isEmpty ? "休息" : context.state.move)
                                  : (context.state.moveNow ?? "训练中"),
                          systemImage: resting ? "timer" : "figure.strengthtraining.traditional")
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if resting {
                        Text(timerInterval: Date.now...context.state.endAt, countsDown: true)
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .frame(width: 70, alignment: .trailing)
                    } else {
                        Text("第 \(max(1, context.state.setNo)) 组")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .frame(width: 70, alignment: .trailing)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(resting ? "休息中" : "已记 \(max(1, context.state.setNo) - 1) 组")
                        .font(.system(size: 11))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(resting
                         ? twRestNextLine(context.state, empty: "歇够了点开继续下一组")
                         : (context.attributes.plan.isEmpty ? "点开回到训练" : context.attributes.plan))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } compactLeading: {
                Image(systemName: resting ? "timer" : "figure.strengthtraining.traditional")
            } compactTrailing: {
                if resting {
                    Text(timerInterval: Date.now...context.state.endAt, countsDown: true)
                        .monospacedDigit()
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: 44)
                } else {
                    Text("\(max(1, context.state.setNo))")
                        .font(.system(size: 12, weight: .bold))
                        .frame(maxWidth: 44)
                }
            } minimal: {
                Image(systemName: resting ? "timer" : "figure.strengthtraining.traditional")
            }
        }
    }
}
