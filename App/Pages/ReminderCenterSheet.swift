import SwiftUI
import UIKit

/// 提醒中心：喝水、久坐、睡前、周报、证书到期统一在一页管。
/// 全部是本地日历通知，不联网、不依赖服务端，也不吃免费签名的限制。
struct ReminderCenterSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var denied = false
    @State private var refresh = 0
    @State private var savedFlash = ""

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    summaryCard
                    waterCard
                    sitCard
                    sleepCard
                    weeklyCard
                    expiryCard
                    otherCard
                    Text("全部走系统本地通知，飞行模式也会按时响。训练进行中会先撤掉喝水/久坐，练完自动排回来。")
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
                .padding(.bottom, 24)
            }
        }
        .accessibilityIdentifier("reminderCenterSheet")
        .onAppear {
            Task { denied = await TWNotify.denied() }
            if ProcessInfo.processInfo.arguments.contains("-twReminderDemo") {
                TWNotify.set(.water, true)
                TWNotify.set(.sit, true)
                TWNotify.set(.sleep, true)
                TWNotify.set(.weekly, true)
                TWNotify.reschedule()
                refresh += 1
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("提醒中心")
                    .font(TWFont.headline.weight(.heavy))
                    .foregroundStyle(TWColor.ink)
                Text("几点提醒、隔多久一次，都在这一页改。")
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink3)
            }
            Spacer(minLength: 8)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(TWFont.caption.weight(.bold))
                    .foregroundStyle(TWColor.ink2)
                    .frame(width: 32, height: 32)
                    .background { Circle().fill(TWColor.glass(0.6)) }
            }
            .buttonStyle(.twQuiet)
            .accessibilityLabel("关闭提醒中心")
        }
    }

    private var summaryCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.badge.fill")
                .font(.tw(16, .bold))
                .foregroundStyle(TWColor.purple)
                .frame(width: 36, height: 36)
                .background { RoundedRectangle(cornerRadius: 10).fill(TWColor.purple.opacity(0.12)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(activeCount > 0 ? "已开启 \(activeCount) 项提醒" : "提醒都关着")
                    .font(.tw(13.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Text(denied ? "系统通知被关了，点右上角去系统开启" : "改完立即生效，不用保存")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(denied ? TWColor.coral : TWColor.ink3)
            }
            Spacer(minLength: 0)
            if denied {
                Button("去开启") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .font(TWFont.caption.weight(.bold))
                .foregroundStyle(TWColor.coral)
                .buttonStyle(.twQuiet)
            }
        }
        .padding(12)
        .twGlass(radius: 16)
    }

    private var activeCount: Int {
        TWNotify.Kind.allCases.filter { TWNotify.isOn($0) }.count + (TWNotify.isExpiryOn ? 1 : 0)
    }

    // MARK: - 喝水

    private var waterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            toggleHeader(icon: "drop.fill", tint: TWColor.blue,
                         title: "喝水提醒",
                         detail: TWNotify.isOn(.water)
                            ? "每天 \(TWReminderPlan.hm(TWNotify.waterStart))–\(TWReminderPlan.hm(TWNotify.waterEnd)) · 每 \(TWNotify.waterEvery / 60) 小时"
                            : "关着 · 开起来按下面时段提醒",
                         isOn: onOff(.water), id: "reminderWaterToggle")
            if TWNotify.isOn(.water) {
                timeRange(start: TWNotify.waterStart, end: TWNotify.waterEnd,
                          setStart: { TWNotify.setWaterStart($0); reschedule() },
                          setEnd: { TWNotify.setWaterEnd($0); reschedule() })
                Picker("间隔", selection: Binding(
                    get: { TWNotify.waterEvery },
                    set: { TWNotify.setWaterEvery($0); reschedule() })) {
                    Text("每 1 小时").tag(60)
                    Text("每 2 小时").tag(120)
                    Text("每 3 小时").tag(180)
                }
                .pickerStyle(.segmented)
                slotPreview(TWNotify.waterSlots)
            }
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    // MARK: - 久坐

    private var sitCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            toggleHeader(icon: "figure.walk", tint: TWColor.mint,
                         title: "久坐提醒",
                         detail: TWNotify.isOn(.sit)
                            ? "每天 \(TWReminderPlan.hm(TWNotify.sitStart))–\(TWReminderPlan.hm(TWNotify.sitEnd)) · 每 \(TWNotify.sitEvery) 分钟"
                            : "关着 · 工作学习时每 90 分钟拉你起来走两步",
                         isOn: onOff(.sit), id: "reminderSitToggle")
            if TWNotify.isOn(.sit) {
                timeRange(start: TWNotify.sitStart, end: TWNotify.sitEnd,
                          setStart: { TWNotify.setSitStart($0); reschedule() },
                          setEnd: { TWNotify.setSitEnd($0); reschedule() })
                Picker("间隔", selection: Binding(
                    get: { TWNotify.sitEvery },
                    set: { TWNotify.setSitEvery($0); reschedule() })) {
                    Text("45 分钟").tag(45)
                    Text("60 分钟").tag(60)
                    Text("90 分钟").tag(90)
                    Text("120 分钟").tag(120)
                }
                .pickerStyle(.segmented)
                slotPreview(TWNotify.sitSlots)
            }
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    // MARK: - 睡前

    private var sleepCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            toggleHeader(icon: "moon.zzz.fill", tint: TWColor.violet,
                         title: "睡前记录",
                         detail: TWNotify.isOn(.sleep) ? "每天 \(TWReminderPlan.hm(TWNotify.sleepMinute)) 提醒记睡眠" : "关着",
                         isOn: onOff(.sleep), id: "reminderSleepToggle")
            if TWNotify.isOn(.sleep) {
                timeRow(title: "每天几点", minutes: TWNotify.sleepMinute) {
                    TWNotify.setSleepMinute($0); reschedule()
                }
            }
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    // MARK: - 周报

    private var weeklyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            toggleHeader(icon: "doc.text.image", tint: TWColor.amber,
                         title: "周报提醒",
                         detail: TWNotify.isOn(.weekly)
                            ? "每\(TWReminderPlan.weekdays[TWNotify.weeklyWeekday - 1]) \(TWReminderPlan.hm(TWNotify.weeklyMinute)) 提醒看上周总结"
                            : "关着",
                         isOn: onOff(.weekly), id: "reminderWeeklyToggle")
            if TWNotify.isOn(.weekly) {
                HStack {
                    Text("星期")
                        .font(.tw(12.5, .semibold))
                        .foregroundStyle(TWColor.ink2)
                    Spacer(minLength: 0)
                    Picker("星期", selection: Binding(
                        get: { TWNotify.weeklyWeekday },
                        set: { TWNotify.setWeeklyWeekday($0); reschedule() })) {
                        ForEach(1...7, id: \.self) { w in
                            Text(TWReminderPlan.weekdays[w - 1]).tag(w)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(TWColor.purple)
                }
                timeRow(title: "几点", minutes: TWNotify.weeklyMinute) {
                    TWNotify.setWeeklyMinute($0); reschedule()
                }
            }
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    // MARK: - 证书到期

    private var expiryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            toggleHeader(icon: "checkmark.seal.fill", tint: TWColor.coral,
                         title: "签名到期提醒",
                         detail: TWNotify.isExpiryOn
                            ? "第 5 天 09:00 提醒重装 · 当前\(TWSideload.dayText)"
                            : "关着 · 免费签名 7 天到期，第 5 天提醒最稳",
                         isOn: Binding(
                            get: { TWNotify.isExpiryOn },
                            set: { on in
                                TWNotify.setExpiryOn(on)
                                if on {
                                    Task {
                                        _ = await TWNotify.requestPermission()
                                        TWNotify.scheduleExpiryIfOn()
                                    }
                                } else {
                                    TWNotify.cancelExpiry()
                                }
                                refresh += 1
                            }),
                         id: "reminderExpiryToggle")
            Text("免费签名每次重装能吃 7 天；第 5 天提醒后，连数据线重装一遍即可，记录都在。")
                .font(TWFont.micro)
                .foregroundStyle(TWColor.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    // MARK: - 其他

    private var otherCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("其他定时")
                .font(.tw(13, .bold))
                .foregroundStyle(TWColor.ink2)
            toggleHeader(icon: "figure.strengthtraining.traditional", tint: TWColor.purple,
                         title: "训练提醒",
                         detail: "每天 19:00 · 到了训练日提前两小时也会提醒",
                         isOn: onOff(.train), id: "reminderTrainToggle")
            Rectangle().fill(TWColor.ink3.opacity(0.10)).frame(height: 0.6)
            toggleHeader(icon: "scalemass.fill", tint: TWColor.blue,
                         title: "称体重",
                         detail: "每天 07:30 · 空腹上秤，记一笔趋势才有意义",
                         isOn: onOff(.weigh), id: "reminderWeighToggle")
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    // MARK: - 小组件

    private func toggleHeader(icon: String, tint: Color, title: String, detail: String,
                              isOn: Binding<Bool>, id: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.tw(14, .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background { RoundedRectangle(cornerRadius: 9).fill(tint.opacity(0.12)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.tw(14, .semibold))
                    .foregroundStyle(TWColor.ink)
                Text(detail)
                    .font(TWFont.micro)
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(TWColor.purple)
                .accessibilityLabel(title)
                .accessibilityIdentifier(id)
        }
    }

    private func onOff(_ k: TWNotify.Kind) -> Binding<Bool> {
        Binding(
            get: { TWNotify.isOn(k) },
            set: { on in
                TWNotify.set(k, on)
                if on {
                    Task {
                        let ok = await TWNotify.requestPermission()
                        await MainActor.run { denied = !ok }
                    }
                }
                TWNotify.reschedule()
                refresh += 1
            }
        )
    }

    private func timeRange(start: Int, end: Int,
                           setStart: @escaping (Int) -> Void,
                           setEnd: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 10) {
            timeRow(title: "开始", minutes: start, onChange: setStart)
            timeRow(title: "结束", minutes: end, onChange: setEnd)
        }
    }

    private func timeRow(title: String, minutes: Int, onChange: @escaping (Int) -> Void) -> some View {
        HStack {
            Text(title)
                .font(.tw(12.5, .semibold))
                .foregroundStyle(TWColor.ink2)
            Spacer(minLength: 0)
            DatePicker("", selection: Binding(
                get: { dateFrom(minutes) },
                set: { onChange(minutesFrom($0)) }),
                       displayedComponents: .hourAndMinute)
                .labelsHidden()
                .datePickerStyle(.compact)
        }
    }

    private func slotPreview(_ slots: [TWReminderPlan.Slot]) -> some View {
        Text(slots.map { String(format: "%02d:%02d", $0.hour, $0.minute) }.joined(separator: " · "))
            .font(.tw(10.5, .semibold))
            .foregroundStyle(TWColor.purple)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("提醒时间：\(slots.map { String(format: "%02d点%02d分", $0.hour, $0.minute) }.joined(separator: "，"))")
    }

    private func reschedule() {
        TWNotify.reschedule()
        refresh += 1
    }

    private func dateFrom(_ minutes: Int) -> Date {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        return start.addingTimeInterval(TimeInterval(minutes * 60))
    }

    private func minutesFrom(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

private extension TWNotify {
    /// 开关证书到期提醒后立刻按当前安装周期重排那条一次性通知。
    static func scheduleExpiryIfOn() {
        scheduleExpiry(installAt: TWSideload.installAt)
    }
}