import Foundation

/// 版本的唯一来源。
///
/// 3.75 那个包里 Widget 的 `CFBundleShortVersionString` 是 `1.0`、构建号是 `1`，
/// 主 App 却是 `3.75` / `146` —— 因为 project.yml 里只有主 App 和手表写了
/// `$(MARKETING_VERSION)`，Widget 目标漏了，落到 Xcode 默认值，上传时会被
/// ITMS 的版本一致性校验直接拒掉。
///
/// 同理，页面里各读各的 `Bundle.main.infoDictionary` 也容易读到不一致的值。
/// 现在统一走这里：要版本、要构建号、要提交号，都从 TWAppInfo 拿。
enum TWAppInfo {
    /// 3.76
    static var version: String { info("CFBundleShortVersionString") ?? "0.0" }

    /// 146（CI 用 run number，本地是 1）
    static var build: String { info("CFBundleVersion") ?? "0" }

    /// 提交前 7 位；本地构建写的是 local，对外一律当空处理
    static var commit: String {
        let c = info("TWCommit") ?? ""
        return c == "local" ? "" : c
    }

    static var bundleID: String { info("CFBundleIdentifier") ?? "com.tiancaiwei.app" }
    static var displayName: String { info("CFBundleDisplayName") ?? "Persist" }

    /// 「3.76 (146) · 750aa2a」；没有提交号时不留尾巴
    static var full: String {
        commit.isEmpty ? "\(version) (\(build))" : "\(version) (\(build)) · \(commit)"
    }

    /// 排障用：把三个 bundle 的版本拼成一行，检查扩展有没有跟上主 App
    static var consistencyLine: String {
        "app \(version)/\(build) · commit \(commit.isEmpty ? "-" : commit)"
    }

    private static func info(_ key: String) -> String? {
        guard let v = Bundle.main.infoDictionary?[key] as? String, !v.isEmpty else { return nil }
        return v
    }
}