import SwiftUI
import UIKit

/// 换主题时 `content.id` 会重建整页，SwiftUI 自带的 ScrollView 会回到顶部。
/// 这里不接管滚动逻辑，只在底层 UIScrollView 上记录 contentOffset，
/// 等新页面装好后把同一个值写回去，保留用户当前看到的位置。
struct TWScrollKeeper: UIViewRepresentable {
    let restoreY: CGFloat?
    let restoreKey: String
    let onChange: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onChange: onChange) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        DispatchQueue.main.async { context.coordinator.attach(to: view) }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onChange = onChange
        context.coordinator.setRestore(restoreY, key: restoreKey)
        DispatchQueue.main.async { context.coordinator.attach(to: uiView) }
        context.coordinator.restoreIfNeeded()
    }

    final class Coordinator {
        var onChange: (CGFloat) -> Void
        var pendingRestore: CGFloat?
        private weak var scrollView: UIScrollView?
        private var observation: NSKeyValueObservation?
        private var restoredValue: CGFloat?
        private var restoreKey: String = ""
        private var isRestoring = false

        init(onChange: @escaping (CGFloat) -> Void) {
            self.onChange = onChange
        }

        func attach(to view: UIView) {
            guard scrollView == nil else { return }
            var parent = view.superview
            while let current = parent {
                if let sv = current as? UIScrollView {
                    scrollView = sv
                    observation = sv.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
                        guard let self, !self.isRestoring else { return }
                        self.onChange(sv.contentOffset.y)
                    }
                    restoreIfNeeded()
                    return
                }
                parent = current.superview
            }
        }

        func setRestore(_ y: CGFloat?, key: String) {
            if key != restoreKey {
                restoreKey = key
                restoredValue = nil
            }
            pendingRestore = y
        }

        func restoreIfNeeded() {
            guard let y = pendingRestore, let sv = scrollView else { return }
            guard restoredValue != y else { return }
            restoredValue = y
            isRestoring = true
            // 等 SwiftUI 把新内容的 contentSize 算完再落位置，否则会被布局覆写
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self, weak sv] in
                defer { self?.isRestoring = false }
                guard let sv else { return }
                // 顶部静止位置是 -adjustedContentInset.top，不是 0；
                // 强行钳到 0 会把标题顶进状态栏。底部仍按内容高度钳住。
                let minY = -sv.adjustedContentInset.top
                let maxY = max(minY, sv.contentSize.height - sv.bounds.height + sv.adjustedContentInset.bottom)
                sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: min(max(minY, y), maxY)), animated: false)
            }
        }
    }
}
