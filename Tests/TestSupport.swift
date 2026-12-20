import Foundation

// 单测目标不拉 Store.swift（会带进整个 App），这里补上它用到的日期 key 扩展。
extension DateFormatter {
    static let twDay: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}
