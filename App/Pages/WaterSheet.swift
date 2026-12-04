import SwiftUI
import UIKit

struct WaterSheet: View {
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss

    @State private var cup: Int = 250
    @State private var target: Int = 8
    @State private var customText = ""

    private let presets = [150, 200, 250, 300, 350, 400]

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    header
                    cupCard
                    targetCard
                    totalCard
                    saveButton
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            cup = store.cupSize
            target = store.waterTarget
            customText = "\(store.cupSize)"
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Capsule()
                .fill(TWColor.ink3.opacity(0.4))
                .frame(width: 34, height: 4)
                .padding(.top, 8)
            Text("饮水设置")
                .font(.tw(20, .heavy))
                .foregroundStyle(TWColor.ink)
            Text("按你自己的杯子来算，不用迁就默认的 250ml")
                .font(TWFont.caption)
                .foregroundStyle(TWColor.ink3)
        }
        .padding(.top, 4)
    }

    private var cupCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "cup.and.saucer.fill")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.blue)
                Text("每杯容量")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("\(cup) ml")
                    .font(.tw(15, .heavy, .rounded))
                    .foregroundStyle(TWColor.blue)
                    .contentTransition(.numericText())
            }

            HStack(spacing: 7) {
                ForEach(presets, id: \.self) { v in
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        withAnimation(.snappy(duration: 0.18)) {
                            cup = v
                            customText = "\(v)"
                        }
                    } label: {
                        Text("\(v)")
                            .font(TWFont.caption.weight(.bold).design(.rounded))
                            .foregroundStyle(cup == v ? .white : TWColor.ink2)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(cup == v
                                          ? AnyShapeStyle(LinearGradient(colors: [TWColor.blue, TWColor.mint],
                                                                         startPoint: .leading, endPoint: .trailing))
                                          : AnyShapeStyle(TWColor.glass(0.6)))
                            }
                    }
                    .buttonStyle(.twQuiet)
                }
            }

            HStack(spacing: 8) {
                Text("自定义")
                    .font(TWFont.caption.weight(.semibold))
                    .foregroundStyle(TWColor.ink3)
                TextField("如 280", text: $customText)
                    .font(.tw(15, .bold, .rounded))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(TWColor.ink)
                    .frame(width: 90)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(TWColor.glass(0.6))
                    }
                    .onChange(of: customText) { _, newValue in
                        if let v = Int(newValue), v >= 50, v <= 1000 { cup = v }
                    }
                Text("ml")
                    .font(TWFont.caption.weight(.bold))
                    .foregroundStyle(TWColor.ink3)
                Spacer()
            }
        }
        .padding(16)
        .twGlass()
    }

    /// 推荐饮水量按最新体重 × 35ml 算，再换算成当前杯容量
    private var waterWeight: Double {
        store.bodyWeight > 0 ? store.bodyWeight : (store.weightLogs.last?.kg ?? 0)
    }

    private var recommendedCups: Int {
        guard waterWeight > 0 else { return 8 }
        return min(16, max(4, Int((waterWeight * 35 / Double(max(cup, 50))).rounded())))
    }

    private var targetCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "target")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.purple)
                Text("每天几杯")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("\(target) 杯")
                    .font(.tw(15, .heavy, .rounded))
                    .foregroundStyle(TWColor.purple)
                    .contentTransition(.numericText())
            }

            if waterWeight > 0 {
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) { target = recommendedCups }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "wand.and.stars")
                            .font(TWFont.micro.weight(.bold))
                        Text("按体重 \(Int(waterWeight))kg 推荐 \(recommendedCups) 杯")
                            .font(TWFont.caption.weight(.bold))
                        Spacer(minLength: 0)
                        Text("\(recommendedCups * cup) ml")
                            .font(TWFont.micro.weight(.semibold))
                            .foregroundStyle(TWColor.ink3)
                    }
                    .foregroundStyle(TWColor.blue)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(TWColor.blue.opacity(0.10))
                    }
                }
                .buttonStyle(.twQuiet)
            }

            HStack(spacing: 14) {
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.snappy(duration: 0.18)) { target = max(2, target - 1) }
                } label: {
                    Image(systemName: "minus")
                        .font(.tw(15, .bold))
                        .foregroundStyle(TWColor.ink2)
                        .frame(width: 46, height: 42)
                        .background {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(TWColor.glass(0.6))
                        }
                }
                .buttonStyle(.twQuiet)

                HStack(spacing: 3) {
                    ForEach(0..<min(target, 12), id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(i < target
                                  ? AnyShapeStyle(LinearGradient(colors: [TWColor.blue, TWColor.mint],
                                                                 startPoint: .bottom, endPoint: .top))
                                  : AnyShapeStyle(TWColor.glass(0.4)))
                            .frame(width: 9, height: 18)
                    }
                }
                .frame(maxWidth: .infinity)

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.snappy(duration: 0.18)) { target = min(16, target + 1) }
                } label: {
                    Image(systemName: "plus")
                        .font(.tw(15, .bold))
                        .foregroundStyle(TWColor.ink2)
                        .frame(width: 46, height: 42)
                        .background {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(TWColor.glass(0.6))
                        }
                }
                .buttonStyle(.twQuiet)
            }

            Text("一般成年人每天 1500–2000 ml，训练日加 500 ml。天热或出汗多就再往上加。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .twGlass()
    }

    private var totalCard: some View {
        VStack(spacing: 6) {
            Text("每日目标")
                .font(.tw(11.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(target * cup)")
                    .font(.tw(34, .heavy, .rounded))
                    .foregroundStyle(TWColor.ink)
                    .contentTransition(.numericText())
                    .monospacedDigit()
                Text("ml")
                    .font(.tw(13, .bold))
                    .foregroundStyle(TWColor.ink3)
            }
            Text("\(target) 杯 × \(cup) ml")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
        }
        .padding(16)
        .twGlass()
    }

    private var saveButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            store.cupSize = cup
            store.waterTarget = target
            store.persist()
            dismiss()
        } label: {
            Text("保存")
                .font(.tw(16, .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [TWColor.blue, TWColor.mint],
                                             startPoint: .leading, endPoint: .trailing))
                }
        }
        .buttonStyle(.twQuiet)
    }
}
