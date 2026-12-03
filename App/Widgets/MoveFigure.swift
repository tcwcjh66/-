import SwiftUI

/// 动作缩略图：优先用真实动作照片（统一双色调），没有素材时退回系统人形符号。
/// 只负责“一眼认出是哪个动作”，细节仍交给动作要点文字。
struct MoveFigure: View {
    let name: String
    var size: CGFloat = 42
    var active: Bool = false

    private var media: MoveMedia? { MoveMediaLibrary.media(for: name) }

    var body: some View {
        Group {
            if let media {
                Image(media.startAsset)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .overlay {
                        LinearGradient(
                            colors: [.clear, TWColor.purple.opacity(0.28)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
            } else {
                symbolFallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .strokeBorder(active ? Color.white.opacity(0.92) : Color.white.opacity(0.18),
                              lineWidth: active ? 2 : 0.8)
        }
        .shadow(color: active ? TWColor.purple.opacity(0.35) : .clear,
                radius: active ? 10 : 0, y: active ? 5 : 0)
        .accessibilityHidden(true)
    }

    private var symbolFallback: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(
                    colors: active
                        ? [TWColor.purple.opacity(0.85), TWColor.blue.opacity(0.75)]
                        : [TWColor.purple.opacity(0.16), TWColor.violet.opacity(0.10)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))

            Image(systemName: symbol)
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(active ? .white : TWColor.purple)
                .symbolRenderingMode(.hierarchical)
        }
    }

    private var symbol: String {
        let n = name
        if n.contains("深蹲") || n.contains("腿举") || n.contains("分腿蹲") || n.contains("提踵") || n.contains("臀桥") {
            return "figure.strengthtraining.functional"
        }
        if n.contains("卷腹") || n.contains("平板") || n.contains("核心") || n.contains("举腿") || n.contains("俄罗斯") {
            return "figure.core.training"
        }
        if n.contains("跑") || n.contains("跳绳") || n.contains("单脚跳") {
            return "figure.run"
        }
        if n.contains("拉伸") || n.contains("瑜伽") || n.contains("放松") {
            return "figure.flexibility"
        }
        if n.contains("划船") || n.contains("引体") || n.contains("下拉") || n.contains("硬拉") {
            return "figure.rowing"
        }
        if n.contains("推举") || n.contains("平举") || n.contains("飞鸟") || n.contains("弯举") || n.contains("夹胸") {
            return "dumbbell.fill"
        }
        return "figure.strengthtraining.traditional"
    }
}
