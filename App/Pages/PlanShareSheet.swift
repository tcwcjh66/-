import SwiftUI
import UIKit

/// 3.112：把一个训练方案导出成口令，发给朋友在 Persist 里导入。
struct PlanShareSheet: View {
    let plan: PlanTemplate
    let code: String
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    private var shareText: String {
        "Persist 训练方案「\(plan.name)」\n\(code)\n打开 Persist → 训练 → 导入方案，粘贴这串口令即可。"
    }

    private var totalItems: Int {
        plan.days.reduce(0) { $0 + $1.items.count }
    }

    var body: some View {
        ZStack {
            AuroraBG()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.35))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("分享方案")
                                .font(.tw(26, .heavy))
                                .foregroundStyle(TWColor.ink)
                                .accessibilityIdentifier("planShareTitle")
                            Text("口令包含动作、组数、次数、休息和自定义重量")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer(minLength: 8)
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.tw(13, .bold))
                                .foregroundStyle(TWColor.ink3)
                                .frame(width: 34, height: 34)
                                .background { Circle().fill(TWColor.glass(0.5)) }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityIdentifier("planShareClose")
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(plan.name)
                            .font(.tw(17, .heavy))
                            .foregroundStyle(TWColor.ink)
                        HStack(spacing: 6) {
                            pill("\(plan.days.count) 天")
                            pill("\(totalItems) 个动作")
                            pill(plan.level)
                            pill(plan.tag)
                        }
                        Text(plan.summary)
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .twGlass(radius: 18)

                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text("方案口令")
                                .font(.tw(12.5, .bold))
                                .foregroundStyle(TWColor.ink)
                            Spacer()
                            Text("\(max(1, code.count / 4)) 字符左右")
                                .font(.tw(9.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Text(code)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(TWColor.ink2)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(TWColor.glass(0.42))
                            }
                            .accessibilityIdentifier("planShareCode")
                    }
                    .padding(14)
                    .twGlass(radius: 18)

                    Button {
                        UIPasteboard.general.string = code
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        withAnimation(.snappy(duration: 0.2)) { copied = true }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc.fill")
                            Text(copied ? "已复制到剪贴板" : "复制方案口令")
                                .font(.tw(14.5, .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityIdentifier("planShareCopy")

                    ShareLink(item: shareText, preview: SharePreview("Persist 训练方案")) {
                        HStack(spacing: 7) {
                            Image(systemName: "square.and.arrow.up")
                            Text("用系统分享发给朋友")
                                .font(.tw(14, .bold))
                        }
                        .foregroundStyle(TWColor.purple)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background { RoundedRectangle(cornerRadius: 15).fill(TWColor.purple.opacity(0.11)) }
                    }
                    .accessibilityIdentifier("planShareSend")

                    Text("对方打开 Persist → 训练 → 方案栏末尾的「导入方案」，粘贴口令即可生成自定义方案。口令只包含方案本身，不含你的训练记录。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 20)
                }
                .padding(.horizontal, 18)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planShareSheet")
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.tw(10, .semibold))
            .foregroundStyle(TWColor.purple)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background { Capsule().fill(TWColor.purple.opacity(0.10)) }
    }
}

/// 3.112：粘贴一条 PST1. 口令，预览后导入为自定义方案并设为当前方案。
struct PlanImportSheet: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var parsed: TWSharedPlan?
    @State private var errorMsg: String?
    @State private var importedName: String?

    private var canParse: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            AuroraBG()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.35))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("导入方案")
                                .font(.tw(26, .heavy))
                                .foregroundStyle(TWColor.ink)
                                .accessibilityIdentifier("planImportTitle")
                            Text("粘贴朋友发来的 Persist 方案口令")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer(minLength: 8)
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.tw(13, .bold))
                                .foregroundStyle(TWColor.ink3)
                                .frame(width: 34, height: 34)
                                .background { Circle().fill(TWColor.glass(0.5)) }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityIdentifier("planImportClose")
                    }

                    if let name = importedName {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(TWColor.mint)
                            Text("已导入「\(name)」并设为当前方案")
                                .font(.tw(12.5, .semibold))
                                .foregroundStyle(TWColor.ink)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .twGlass(radius: 14)
                        .accessibilityIdentifier("planImportDoneBanner")
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        TextEditor(text: $text)
                            .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                            .foregroundStyle(TWColor.ink)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 112)
                            .padding(8)
                            .background {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(TWColor.glass(0.42))
                            }
                            .accessibilityIdentifier("planImportTextEditor")
                        HStack(spacing: 8) {
                            Button {
                                if let s = UIPasteboard.general.string, !s.isEmpty {
                                    text = s
                                    parsed = nil
                                    errorMsg = nil
                                }
                            } label: {
                                Label("粘贴剪贴板", systemImage: "doc.on.clipboard")
                                    .font(.tw(12, .semibold))
                                    .foregroundStyle(TWColor.purple)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background { Capsule().fill(TWColor.purple.opacity(0.10)) }
                            }
                            .buttonStyle(.twQuiet)
                            .accessibilityIdentifier("planImportPaste")

                            Spacer(minLength: 0)

                            Button {
                                parse()
                            } label: {
                                Label("识别方案", systemImage: "wand.and.stars")
                                    .font(.tw(12.5, .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background {
                                        Capsule().fill(canParse ? TWColor.purple : TWColor.ink3.opacity(0.3))
                                    }
                            }
                            .buttonStyle(.twQuiet)
                            .disabled(!canParse)
                            .accessibilityIdentifier("planImportParse")
                        }
                    }
                    .padding(12)
                    .twGlass(radius: 18)

                    if let err = errorMsg {
                        Text(err)
                            .font(.tw(11.5, .semibold))
                            .foregroundStyle(TWColor.coral)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("planImportError")
                    }

                    if let p = parsed {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name)
                                        .font(.tw(16, .heavy))
                                        .foregroundStyle(TWColor.ink)
                                        .accessibilityIdentifier("planImportPreviewName")
                                    Text("\(p.days.count) 天 · \(p.days.reduce(0) { $0 + $1.items.count }) 个动作 · \(p.cycle)")
                                        .font(.tw(10.5))
                                        .foregroundStyle(TWColor.ink3)
                                }
                                Spacer(minLength: 4)
                                Text("预览")
                                    .font(.tw(9.5, .bold))
                                    .foregroundStyle(TWColor.mint)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background { Capsule().fill(TWColor.mint.opacity(0.11)) }
                            }
                            ForEach(Array(p.days.enumerated()), id: \.offset) { pair in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(pair.element.title)
                                        .font(.tw(12, .bold))
                                        .foregroundStyle(TWColor.ink2)
                                    Text(pair.element.items.map { "\($0.name) \($0.sets)×\($0.reps)" }
                                        .joined(separator: " · "))
                                        .font(.tw(10.5))
                                        .foregroundStyle(TWColor.ink3)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Button {
                                let idx = store.importSharedPlan(p)
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                importedName = store.allPlans[safePlanIndex: idx]?.name ?? p.name
                                parsed = nil
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "tray.and.arrow.down.fill")
                                    Text("导入并设为当前方案")
                                        .font(.tw(14.5, .bold))
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                                }
                            }
                            .buttonStyle(.twQuiet)
                            .accessibilityIdentifier("planImportConfirm")
                        }
                        .padding(14)
                        .twGlass(radius: 18)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("planImportPreview")
                    }

                    Text("导入的方案会出现在训练页方案列表末尾，可继续编辑或删除；口令只解析方案数据，不会改动你的训练记录。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 20)
                }
                .padding(.horizontal, 18)
            }
        }
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if text.isEmpty, args.contains("-twPlanImportDemo"),
               let first = store.allPlans.first {
                text = TWPlanShare.encode(first)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planImportSheet")
    }

    private func parse() {
        do {
            let p = try TWPlanShare.decode(text)
            parsed = p
            errorMsg = nil
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } catch {
            parsed = nil
            errorMsg = (error as? TWPlanShareError)?.errorDescription ?? "口令无法识别，请确认复制完整"
        }
    }
}

private extension Array where Element == PlanTemplate {
    subscript(safePlanIndex index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
