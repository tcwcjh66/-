import Foundation

#if canImport(ActivityKit)
import ActivityKit

/// 锁屏「息屏岛」：把今天的完成度、饮水、训练组数常驻在锁屏和灵动岛。
/// 纯本地 Activity，不依赖推送，也不需要额外 entitlement。
struct TWDayAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var pct: Int
        var goals: Int
        var water: Int
        var waterTarget: Int
        var sets: Int
        var kcal: Int
        var message: String
        var updatedAt: Date
    }

    /// yyyy-MM-dd，跨天时旧卡自然过期
    var day: String
}
#endif
