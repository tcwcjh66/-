import SwiftUI

/// Duo 首页：左栏今天，右栏随身记忆。宽屏展开时像两张并排的卡片，
/// 合上后仍回到原来的单栏首页。
struct DuoHomePage: View {
    var onOpenFlow: () -> Void
    var onOpenMove: (String) -> Void

    var body: some View {
        GeometryReader { geo in
            let leftRatio: CGFloat = geo.size.width < 650 ? 0.46 : 0.50
            HStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        TodayPage(onOpenFlow: onOpenFlow, onOpenMove: onOpenMove)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 34)
                    .padding(.bottom, 120)
                }
                .frame(width: geo.size.width * leftRatio)

                Rectangle()
                    .fill(TWColor.ink.opacity(0.07))
                    .frame(width: 0.7)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        MemoryPage()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 34)
                    .padding(.bottom, 120)
                }
            }
        }
    }
}
