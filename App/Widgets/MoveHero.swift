import SwiftUI
import Combine

/// 动作详情的大图：起始位 / 发力位两帧自动交替，像一张会呼吸的动作卡。
struct MoveHero: View {
    let name: String
    var height: CGFloat = 232
    var corner: CGFloat = 24

    @State private var showEnd = false
    @State private var playing = true
    @Environment(\.accessibilityReduceMotion) private var reduce

    private let timer = Timer.publish(every: 1.9, on: .main, in: .common).autoconnect()
    private var media: MoveMedia? { MoveMediaLibrary.media(for: name) }

    var body: some View {
        ZStack {
            if let media {
                Image(media.startAsset)
                    .resizable()
                    .scaledToFill()
                    .opacity(showEnd ? 0 : 1)
                Image(media.endAsset)
                    .resizable()
                    .scaledToFill()
                    .opacity(showEnd ? 1 : 0)
            } else {
                LinearGradient(
                    colors: [TWColor.purple.opacity(0.9), TWColor.blue.opacity(0.75), TWColor.pink.opacity(0.6)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                MoveFigure(name: name, size: min(height * 0.56, 150), active: true)
            }

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.42),
                    .init(color: .black.opacity(0.12), location: 0.62),
                    .init(color: .black.opacity(0.62), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack {
                HStack {
                    if let media, media.approximate {
                        Text("近似示意")
                            .font(.tw(9.5, .bold))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background {
                                Capsule().fill(.black.opacity(0.30))
                                    .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
                            }
                    }
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(showEnd ? "发力位" : "起始位")
                            .font(TWFont.micro.weight(.heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background {
                                Capsule().fill(.black.opacity(0.28))
                                    .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
                            }
                        if let media, !media.primary.isEmpty {
                            Text(media.primary.prefix(3).joined(separator: " · "))
                                .font(TWFont.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        playing.toggle()
                        if !playing {
                            withAnimation(.easeOut(duration: 0.2)) { showEnd = false }
                        }
                    } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(TWFont.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background {
                                Circle().fill(.black.opacity(0.30))
                                    .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
                            }
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityLabel(playing ? "暂停动作演示" : "播放动作演示")
                }
                .padding(14)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(.white.opacity(0.20), lineWidth: 0.8)
        }
        .onReceive(timer) { _ in
            guard playing, !reduce else { return }
            withAnimation(.easeInOut(duration: 0.78)) { showEnd.toggle() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)动作示意，起始位与发力位自动切换")
    }
}
