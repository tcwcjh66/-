import Foundation

/// 用户手动标记「这条精讲视频打不开」的本地状态。
/// 只存动作稳定 code，换名称、换图都不会把标记弄丢；最多留 80 条，避免无限增长。
enum VideoFeedback {
    private static let limit = 80

    static func isBroken(_ code: String, raw: String) -> Bool {
        brokenCodes(raw).contains(code)
    }

    static func markBroken(_ code: String, raw: String) -> String {
        var list = orderedCodes(raw)
        if !list.contains(code) { list.append(code) }
        if list.count > limit { list = Array(list.suffix(limit)) }
        return list.joined(separator: "|")
    }

    static func restore(_ code: String, raw: String) -> String {
        orderedCodes(raw).filter { $0 != code }.joined(separator: "|")
    }

    private static func brokenCodes(_ raw: String) -> Set<String> {
        Set(orderedCodes(raw))
    }

    private static func orderedCodes(_ raw: String) -> [String] {
        raw.split(separator: "|")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
