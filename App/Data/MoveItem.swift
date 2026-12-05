import Foundation

/// 动作库条目。单独成文件，单测只拉这一份模型和 Library.swift，
/// 不需要把整个 Store/页面依赖都拖进测试 target。
struct MoveItem: Identifiable, Hashable {
    /// 稳定 ID：来自图片资产 mv_XX，改名不会丢收藏/PR/历史。
    var id: String { code }
    var code: String { MoveMediaLibrary.code(for: name) ?? "name-\(name)" }
    var name: String
    var group: String
    var equipment: String
    var cue: String
    var pr: String
    var error: String = ""
    var alt: String = ""
    var level: String = "初级"
    var video: String = ""
}
