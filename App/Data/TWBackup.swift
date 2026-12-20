import Foundation
import SwiftUI
import UniformTypeIdentifiers
import CryptoKit

/// 自动备份：一天一次，把整份 JSON 落到 Documents/twbackup/，自动备份留最近 7 份。
/// 导出带 schemaVersion + SHA-256 校验和，导入前先验格式与完整性。
enum TWBackup {
    static let schemaVersion = 3
    static let keepAuto = 7
    static let keepSnapshots = 3

    private static let q = DispatchQueue(label: "tw.backup", qos: .utility)
    private static let dayKey = "tw.backup.lastDay.v1"
    private static let errorKey = "tw.backup.lastError.v1"

    enum BackupError: LocalizedError {
        case notJSON
        case notPersist
        case newerSchema(Int)
        case checksumMismatch

        var errorDescription: String? {
            switch self {
            case .notJSON: return "文件不是有效的 JSON，可能已损坏"
            case .notPersist: return "这不是 Persist 的备份文件，或者文件已经损坏"
            case .newerSchema(let v): return "这份备份来自更新版本的 Persist（schema \(v)），请先升级 App"
            case .checksumMismatch: return "备份校验和不一致，文件可能被改动或损坏"
            }
        }
    }

    struct Summary {
        let schema: Int
        let exportedAt: String
        let hasChecksum: Bool
        let meals: Int
        let sessions: Int
        let weightLogs: Int
        let logs: Int
        let customFoods: Int

        var total: Int { meals + sessions + weightLogs + logs + customFoods }
    }

    static func dir() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("twbackup", isDirectory: true)
    }

    // MARK: - 校验和 / 导入检查

    /// 对除 checksum 字段外的整份 JSON 做排序键序列化，再算 SHA-256。
    static func digest(_ root: [String: Any]) -> String? {
        var copy = root
        copy.removeValue(forKey: "checksum")
        guard JSONSerialization.isValidJSONObject(copy),
              let data = try? JSONSerialization.data(withJSONObject: copy, options: [.sortedKeys]) else {
            return nil
        }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// 导入或恢复前先调用：拦下坏文件、未来版本备份和被篡改的备份。
    static func inspect(_ data: Data) throws -> Summary {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw BackupError.notJSON
        }
        guard (root["app"] as? String).map({ $0.contains("Persist") || $0.contains("天才威") }) == true else {
            throw BackupError.notPersist
        }
        let schema = (root["schemaVersion"] as? NSNumber)?.intValue ?? 1
        guard schema <= schemaVersion else { throw BackupError.newerSchema(schema) }
        let stored = root["checksum"] as? String
        if schema >= 3 || stored != nil {
            guard let stored, let actual = digest(root), stored == actual else {
                throw BackupError.checksumMismatch
            }
        }
        func count(_ key: String) -> Int { (root[key] as? [Any])?.count ?? 0 }
        return Summary(schema: schema,
                       exportedAt: root["exportedAt"] as? String ?? "未知时间",
                       hasChecksum: stored != nil,
                       meals: count("meals"),
                       sessions: count("sessions"),
                       weightLogs: count("weightLogs"),
                       logs: count("dailyLogs"),
                       customFoods: count("customFoods"))
    }

    // MARK: - 自动备份

    /// build 只在真的要备份那天才会执行，平时不做多余的序列化
    static func maybeAutoBackup(build: @escaping () -> String,
                                done: @escaping (String?) -> Void) {
        let today = DateFormatter.twDay.string(from: Date())
        if UserDefaults.standard.string(forKey: dayKey) == today { return }
        UserDefaults.standard.set(today, forKey: dayKey)
        let text = build()

        q.async {
            var err: String? = nil
            do {
                let d = dir()
                try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
                let f = d.appendingPathComponent("tw-\(today).json")
                try text.data(using: .utf8)?.write(to: f, options: .atomic)
                prune()
                UserDefaults.standard.removeObject(forKey: errorKey)
            } catch {
                err = "自动备份没写成：\(error.localizedDescription)"
                UserDefaults.standard.set(err, forKey: errorKey)
            }
            DispatchQueue.main.async { done(err) }
        }
    }

    /// App 内自动备份列表（不含导入前的回滚快照），新的在前。
    static func autoFiles() -> [URL] {
        files().filter { $0.lastPathComponent.hasPrefix("tw-") && !$0.lastPathComponent.contains("before-import") }
    }

    static func snapshotFiles() -> [URL] {
        files().filter { $0.lastPathComponent.contains("before-import") }
    }

    private static func files() -> [URL] {
        guard let fs = try? FileManager.default.contentsOfDirectory(
            at: dir(),
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return [] }
        return fs.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da > db
        }
    }

    static func latestAuto() -> URL? { autoFiles().first }

    static var lastAutoAt: Date? {
        guard let f = latestAuto() else { return nil }
        return (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
    }

    static var lastError: String? { UserDefaults.standard.string(forKey: errorKey) }

    /// 自动备份占用空间与份数，设置页直接展示。
    static func autoStats() -> (count: Int, bytes: Int64) {
        let fs = autoFiles()
        let bytes = fs.reduce(Int64(0)) { sum, url in
            sum + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return (fs.count, bytes)
    }

    static func sizeText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// 手动「立即备份」：同步写完给界面一个明确成败，同时把当天自动备份标记为已完成。
    @discardableResult
    static func backupNow(build: () -> String) -> Bool {
        let today = DateFormatter.twDay.string(from: Date())
        let text = build()
        do {
            let d = dir()
            try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
            let f = d.appendingPathComponent("tw-\(today).json")
            try text.data(using: .utf8)?.write(to: f, options: .atomic)
            prune()
            UserDefaults.standard.set(today, forKey: dayKey)
            UserDefaults.standard.removeObject(forKey: errorKey)
            TWLog.add("backup", "手动备份 → tw-\(today).json")
            return true
        } catch {
            let msg = "备份失败：\(error.localizedDescription)"
            UserDefaults.standard.set(msg, forKey: errorKey)
            TWLog.add("backup", "手动备份失败：\(error.localizedDescription)")
            return false
        }
    }

    /// 导入前的一次性快照：名字带 before-import，与日常自动备份区分开。
    /// 恢复错了还能拿它回滚。
    static func writeNow(build: String) {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        let name = "tw-before-import-\(f.string(from: Date())).json"
        q.async {
            do {
                let d = dir()
                try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
                try build.data(using: .utf8)?.write(to: d.appendingPathComponent(name), options: .atomic)
                prune()
                TWLog.add("backup", "导入前快照 → \(name)")
            } catch {
                TWLog.add("backup", "导入前快照失败：\(error.localizedDescription)")
            }
        }
    }

    /// 自动备份只留最近 7 份，导入前快照只留最近 3 份；其他文件不碰。
    private static func prune() {
        let all = files()
        let autos = all.filter { $0.lastPathComponent.hasPrefix("tw-") && !$0.lastPathComponent.contains("before-import") }
        let snaps = all.filter { $0.lastPathComponent.contains("before-import") }
        for f in autos.dropFirst(keepAuto) { try? FileManager.default.removeItem(at: f) }
        for f in snaps.dropFirst(keepSnapshots) { try? FileManager.default.removeItem(at: f) }
    }

    // MARK: - 导出到「文件」/ iCloud Drive

    static func defaultExportName() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return "Persist-数据备份-\(f.string(from: Date()))"
    }
}

/// SwiftUI fileExporter 用的 JSON 文档；不依赖分享面板，可直接存进 iCloud Drive。
struct TWBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        let data = configuration.file.regularFileContents ?? Data()
        text = String(data: data, encoding: .utf8) ?? ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
