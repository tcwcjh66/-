import SwiftUI
import SafariServices

struct VideoLink: Identifiable {
    let id = UUID()
    let url: URL
}

/// 动作详情里的教学视频不再跳出 App，用系统 Safari 视图内嵌打开。
/// 抖音网页在 SFSafariViewController 里能正常播放；没有 App 时也不会白屏。
struct SafariSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        config.barCollapsingEnabled = true
        let vc = SFSafariViewController(url: url, configuration: config)
        vc.preferredControlTintColor = UIColor(red: 0.55, green: 0.32, blue: 0.95, alpha: 1)
        vc.dismissButtonStyle = .done
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
