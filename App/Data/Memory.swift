import Foundation
import Combine

// MARK: - 随身记忆
//
// 目标不是“把 24 小时音频堆在手机里”，而是把一天切成可回看的片段：
// 手表/手机录音 → 分段落盘 → 7 天本地保留 → 文字时间线 → AI 日复盘。
// 音频只存本机 Documents/twmemory，JSON 只存元数据，备份时不会把几百 MB
// 音频塞进备份文件里。

struct MemorySegment: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: String                 // yyyy-MM-dd
    var start: Date
    var duration: TimeInterval
    var source: String               // watch / phone / demo
    var file: String?                // Documents/twmemory/audio/ 下的文件名
    var transcript: String
    var tag: String
    var transferred: Bool = true
    var important: Bool = false

    var timeText: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: start)
    }

    var durationText: String {
        let m = Int(duration / 60)
        if m >= 60 { return "\(m / 60) 小时 \(m % 60) 分" }
        return "\(max(1, m)) 分钟"
    }
}

struct MemoryHighlight: Codable, Identifiable, Hashable {
    var id = UUID()
    var time: String
    var title: String
    var detail: String
    var tag: String
}

struct MemoryAction: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var done: Bool = false
}

struct MemoryDay: Codable, Identifiable, Hashable {
    var id: String { date }
    var date: String                 // yyyy-MM-dd
    var summary: String
    var keywords: [String]
    var highlights: [MemoryHighlight]
    var actions: [MemoryAction]
    var segments: [MemorySegment]
    /// 当天实际开机采集的秒数（含无人说话的安静段）。有效人声看 segments。
    var capturedSeconds: Double

    var totalSeconds: Double {
        segments.reduce(0) { $0 + $1.duration }
    }

    var effectiveText: String {
        let s = Int(totalSeconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        if h > 0 { return "\(h) 小时 \(m) 分" }
        return "\(max(1, m)) 分钟"
    }

    /// 以 75 kbps 左右的压缩估算，和视频里“815 MB / 一天”的量级对齐。
    var storageMB: Double {
        capturedSeconds * 0.0094
    }

    var storageText: String {
        storageMB >= 1024 ? String(format: "%.1f GB", storageMB / 1024)
                          : String(format: "%.1f MB", storageMB)
    }

    var weekdayText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEEE"
        guard let d = DateFormatter.twDay.date(from: date) else { return "" }
        return f.string(from: d)
    }

    var shortDateText: String {
        guard let d = DateFormatter.twDay.date(from: date) else { return date }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f.string(from: d)
    }
}

// MARK: - 本地存储

final class TWMemoryStore: ObservableObject {
    static let shared = TWMemoryStore()

    @Published private(set) var days: [MemoryDay] = []
    @Published var retentionDays: Int {
        didSet { UserDefaults.standard.set(retentionDays, forKey: Self.kRetention); cleanup() }
    }
    @Published var autoBackup: Bool {
        didSet { UserDefaults.standard.set(autoBackup, forKey: Self.kAuto) }
    }
    @Published var lastError: String?

    private static let kRetention = "tw.memory.retention.v1"
    private static let kAuto = "tw.memory.auto.v1"
    private static let kSeeded = "tw.memory.seeded.v1"
    private let fm = FileManager.default
    private let root: URL
    private let audioDir: URL
    private let metaURL: URL
    private var saveWork: DispatchWorkItem?

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        root = docs.appendingPathComponent("twmemory", isDirectory: true)
        audioDir = root.appendingPathComponent("audio", isDirectory: true)
        metaURL = root.appendingPathComponent("memory.json")
        try? FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)
        retentionDays = max(1, UserDefaults.standard.object(forKey: Self.kRetention) as? Int ?? 7)
        autoBackup = UserDefaults.standard.object(forKey: Self.kAuto) as? Bool ?? true
        load()
        let seeded = UserDefaults.standard.bool(forKey: Self.kSeeded)
        if days.isEmpty && !seeded {
            days = Self.demoDays()
            UserDefaults.standard.set(true, forKey: Self.kSeeded)
            saveNow()
        }
    }

    // MARK: 读取 / 保存

    private func load() {
        guard let data = try? Data(contentsOf: metaURL),
              let decoded = try? JSONDecoder().decode([MemoryDay].self, from: data) else { return }
        days = decoded.sorted { $0.date > $1.date }
    }

    private func saveNow() {
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(days.sorted { $0.date > $1.date })
            try data.write(to: metaURL, options: .atomic)
        } catch {
            lastError = "记忆索引保存失败：\(error.localizedDescription)"
        }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.saveNow() }
        }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
    }

    func reload() { load() }

    // MARK: 查询

    var todayKey: String { DateFormatter.twDay.string(from: Date()) }

    var today: MemoryDay {
        if let d = days.first(where: { $0.date == todayKey }) { return d }
        return MemoryDay(date: todayKey, summary: "", keywords: [], highlights: [],
                          actions: [], segments: [], capturedSeconds: 0)
    }

    var recent: [MemoryDay] {
        days.sorted { $0.date > $1.date }
    }

    var allStorageMB: Double {
        days.reduce(0) { $0 + $1.storageMB }
    }

    var allStorageText: String {
        allStorageMB >= 1024 ? String(format: "%.1f GB", allStorageMB / 1024)
                             : String(format: "%.1f MB", allStorageMB)
    }

    func day(_ key: String) -> MemoryDay? {
        days.first { $0.date == key }
    }

    /// 昨天的日期 key，给“导出昨日整天”用。
    var yesterdayKey: String {
        let d = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        return DateFormatter.twDay.string(from: d)
    }

    // MARK: 写入

    @discardableResult
    func addSegment(_ segment: MemorySegment) -> Bool {
        var s = segment
        if s.date.isEmpty { s.date = DateFormatter.twDay.string(from: s.start) }
        if var day = days.first(where: { $0.date == s.date }) {
            day.segments.append(s)
            day.segments.sort { $0.start < $1.start }
            day.capturedSeconds = max(day.capturedSeconds, secondsBetweenStartAndNow(for: s.date))
            if let i = days.firstIndex(where: { $0.date == s.date }) { days[i] = day }
        } else {
            let day = MemoryDay(date: s.date, summary: "", keywords: [], highlights: [],
                                actions: [], segments: [s],
                                capturedSeconds: secondsBetweenStartAndNow(for: s.date))
            days.append(day)
            days.sort { $0.date > $1.date }
        }
        scheduleSave()
        return true
    }

    func importAudio(from url: URL, metadata: [String: Any]) -> Bool {
        let started = (metadata["start"] as? Double).map(Date.init(timeIntervalSince1970:)) ?? Date()
        let duration = metadata["duration"] as? Double ?? 0
        let source = metadata["source"] as? String ?? "watch"
        let name = "mem-\(Int(started.timeIntervalSince1970))-\(UUID().uuidString.prefix(6)).m4a"
        let dest = audioDir.appendingPathComponent(name)
        do {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: url, to: dest)
        } catch {
            lastError = "手表录音导入失败：\(error.localizedDescription)"
            return false
        }
        let seg = MemorySegment(date: DateFormatter.twDay.string(from: started),
                                start: started,
                                duration: duration > 0 ? duration : 60,
                                source: source,
                                file: name,
                                transcript: metadata["transcript"] as? String ?? "",
                                tag: source == "watch" ? "手表" : "手机",
                                transferred: true)
        return addSegment(seg)
    }

    func toggleAction(date: String, id: UUID) {
        guard let i = days.firstIndex(where: { $0.date == date }),
              let j = days[i].actions.firstIndex(where: { $0.id == id }) else { return }
        days[i].actions[j].done.toggle()
        scheduleSave()
    }

    func deleteSegment(_ id: UUID) {        for i in days.indices {
            if let j = days[i].segments.firstIndex(where: { $0.id == id }) {
                if let f = days[i].segments[j].file {
                    try? fm.removeItem(at: audioDir.appendingPathComponent(f))
                }
                days[i].segments.remove(at: j)
            }
        }
        scheduleSave()
    }

    func deleteDay(_ key: String) {
        guard let i = days.firstIndex(where: { $0.date == key }) else { return }
        for s in days[i].segments {
            if let f = s.file { try? fm.removeItem(at: audioDir.appendingPathComponent(f)) }
        }
        days.remove(at: i)
        scheduleSave()
    }

    /// 只清音频，保留文字索引；用户说“我想省空间但不想丢复盘”时用。
    func purgeAudio(before dayKey: String? = nil) {
        let cutoff = dayKey ?? ""
        for i in days.indices where cutoff.isEmpty || days[i].date < cutoff {
            for s in days[i].segments {
                if let f = s.file { try? fm.removeItem(at: audioDir.appendingPathComponent(f)) }
            }
            days[i].segments = days[i].segments.map { s in
                var x = s; x.file = nil; return x
            }
        }
        scheduleSave()
    }

    /// 7 天自动删除。只删音频和整天的元数据，不动今天的。
    func cleanup() {
        guard retentionDays > 0 else { return }
        let cal = Calendar.current
        let limit = cal.date(byAdding: .day, value: -(retentionDays - 1), to: cal.startOfDay(for: Date())) ?? Date()
        let keep = Set((0..<retentionDays).compactMap { i in
            cal.date(byAdding: .day, value: -i, to: Date()).map { DateFormatter.twDay.string(from: $0) }
        })
        for d in days {
            guard let date = DateFormatter.twDay.date(from: d.date) else { continue }
            if date < limit, !keep.contains(d.date) {
                deleteDay(d.date)
            }
        }
        // 超过 7 天但不在上面的边界（服务器换时区等）也删掉音频
        purgeAudio(before: DateFormatter.twDay.string(from: limit))
    }

    func fileURL(for segment: MemorySegment) -> URL? {
        guard let f = segment.file else { return nil }
        let u = audioDir.appendingPathComponent(f)
        return fm.fileExists(atPath: u.path) ? u : nil
    }

    func updateTranscript(segmentID: UUID, text: String) {
        for i in days.indices {
            if let j = days[i].segments.firstIndex(where: { $0.id == segmentID }) {
                days[i].segments[j].transcript = text
                scheduleSave()
                return
            }
        }
    }

    /// 把还没转写的真实录音补成文字。每次最多处理几条，避免一进页面就卡住。
    @MainActor
    func transcribePending(limit: Int = 4) async -> Int {
        var targets: [(UUID, URL)] = []
        for day in days {
            for seg in day.segments where seg.transcript.isEmpty {
                if let url = fileURL(for: seg) {
                    targets.append((seg.id, url))
                    if targets.count >= limit { break }
                }
            }
            if targets.count >= limit { break }
        }
        var done = 0
        for (id, url) in targets {
            if let text = await TWMemoryTranscriber.shared.transcribe(url: url), !text.isEmpty {
                updateTranscript(segmentID: id, text: text)
                done += 1
            }
        }
        return done
    }

    /// 导出当天纯文本，直接进系统分享。
    func transcriptText(for day: MemoryDay) -> String {
        var lines = ["Persist 随身记忆 · \(day.shortDateText) \(day.weekdayText)", ""]
        if !day.summary.isEmpty { lines.append("AI 复盘：\(day.summary)"); lines.append("") }
        for s in day.segments.sorted(by: { $0.start < $1.start }) {
            lines.append("[\(s.timeText)] \(s.transcript.isEmpty ? "（这段没有识别到清晰人声）" : s.transcript)")
        }
        return lines.joined(separator: "\n")
    }

    private func secondsBetweenStartAndNow(for key: String) -> Double {
        guard key == todayKey else { return 86400 }
        let start = Calendar.current.startOfDay(for: Date())
        return max(0, Date().timeIntervalSince(start))
    }

    // MARK: AI 日复盘

    func regenerateSummary(for key: String, useAI: Bool = true) async {
        guard let idx = days.firstIndex(where: { $0.date == key }) else { return }
        let day = days[idx]
        let local = MemoryAI.local(day)
        days[idx].summary = local.summary
        days[idx].keywords = local.keywords
        days[idx].highlights = local.highlights
        days[idx].actions = local.actions
        scheduleSave()

        guard useAI, AIClient.shared.ready else { return }
        if let remote = await MemoryAI.remote(day) {
            guard let i = days.firstIndex(where: { $0.date == key }) else { return }
            days[i].summary = remote.summary
            days[i].keywords = remote.keywords
            days[i].highlights = remote.highlights
            days[i].actions = remote.actions
            scheduleSave()
        }
    }

    // MARK: 演示数据
    //
    // 首次打开先给一周“可看”的数据，避免新用户面对空页面。
    // 所有演示片段 file=nil，不会占音频空间；用户一录音就会接在真实数据后面。

    static func demoDays() -> [MemoryDay] {
        let cal = Calendar.current
        let scripts: [(String, [String], [String])] = [
            ("早上和产品对了一遍本周节奏，重点是把录音入口放到锁屏能一键开始；下午改了三版交互，最后保留了更安静的那版。", ["产品", "录音", "交互"], ["09:12 产品对齐", "14:30 改交互", "18:40 散步"]),
            ("今天大部分时间在写代码，手表录音只在两段会议里开了；晚上把 7 天自动清理的边界重新算了一遍。", ["开发", "会议", "清理"], ["10:05 代码", "15:20 会议", "21:10 修复"]),
            ("出门办事，路上把昨天没听完的一段复盘补了；发现自己答应了两件小事，回来先记进待办。", ["外出", "待办", "复盘"], ["08:40 出门", "13:15 回听", "19:05 整理"]),
            ("下午有点困，录到一段很长的空白；把有效人声阈值调高之后，时间线干净很多。", ["疲惫", "阈值", "整理"], ["14:00 低能量", "16:30 调阈值"]),
            ("和朋友吃饭，聊到一个新功能想法：录音结束后直接生成一张“今天的一句话”。", ["朋友", "灵感"], ["12:30 午饭", "20:10 聊天"]),
            ("整理房间，顺手把旧录音导出；发现上周有一段答应别人的事忘了，补上了。", ["整理", "遗漏"], ["10:20 整理", "17:45 导出"]),
            ("周末补觉，录音开得晚；AI 说今天的关键词是“恢复”，不是“效率”。", ["周末", "恢复"], ["11:30 起床", "15:00 散步"])
        ]
        let texts = [
            "早上好，今天先把昨天没做完的那件事收个尾。",
            "我在想，如果录音只在有人说话的时候才保留，会不会更轻一点。",
            "中午吃什么？楼下那家面馆今天人少。",
            "下午三点开会，记得把上周的数据带上。",
            "这件事我答应了，明天上午之前发给他。",
            "今天有点累，但把该做的都做完了。",
            "晚上散步的时候，脑子里突然冒出来一个界面想法。",
            "先记一下，别忘了给妈妈回电话。",
            "把自动清理改成 7 天，超过就只留文字。",
            "今天先这样，明天再继续。"
        ]
        var out: [MemoryDay] = []
        for i in 0..<7 {
            let date = cal.date(byAdding: .day, value: -i, to: Date()) ?? Date()
            let key = DateFormatter.twDay.string(from: date)
            let s = scripts[i]
            var segs: [MemorySegment] = []
            let times = [9, 11, 14, 16, 18, 20, 22]
            for j in 0..<(i == 0 ? 7 : 6) {
                let h = times[j % times.count]
                let start = cal.date(bySettingHour: h, minute: 8 + j * 3, second: 0, of: date) ?? date
                segs.append(MemorySegment(date: key, start: start,
                                          duration: Double(780 + j * 190),
                                          source: "demo", file: nil,
                                          transcript: texts[(i + j) % texts.count],
                                          tag: ["对话", "灵感", "待办", "恢复", "会议"][j % 5],
                                          transferred: true,
                                          important: j == 2))
            }
            let local = MemoryAI.local(MemoryDay(date: key, summary: "", keywords: s.1,
                                                 highlights: [], actions: [], segments: segs,
                                                 capturedSeconds: i == 0 ? 18_000 : 86_400))
            out.append(MemoryDay(date: key, summary: s.0, keywords: s.2,
                                 highlights: local.highlights, actions: local.actions,
                                 segments: segs,
                                 capturedSeconds: i == 0 ? 18_000 : 86_400))
        }
        return out
    }
}

// MARK: - 本地规则复盘 + 可选远程 AI

enum MemoryAI {
    struct Result {
        var summary: String
        var keywords: [String]
        var highlights: [MemoryHighlight]
        var actions: [MemoryAction]
    }

    static func local(_ day: MemoryDay) -> Result {
        let sorted = day.segments.sorted { $0.start < $1.start }
        let tags = Dictionary(grouping: sorted, by: \.tag)
            .sorted { $0.value.count > $1.value.count }
            .prefix(3).map(\.key)
        let keyword = tags.isEmpty ? ["记录", "日常"] : Array(tags)
        var highs: [MemoryHighlight] = []
        for s in sorted where s.important || highs.count < 3 {
            highs.append(MemoryHighlight(time: s.timeText,
                                         title: s.tag,
                                         detail: s.transcript.isEmpty ? "这一段没有清晰人声，已保留环境音。" : s.transcript,
                                         tag: s.tag))
            if highs.count >= 3 { break }
        }
        if highs.isEmpty {
            highs = [MemoryHighlight(time: "今天", title: "还没有记录",
                                     detail: "点一下录音，先把今天的第一段留下来。", tag: "开始")]
        }
        var acts: [MemoryAction] = []
        for s in sorted where s.transcript.contains("答应") || s.transcript.contains("记得") || s.transcript.contains("别忘了") {
            acts.append(MemoryAction(text: s.transcript))
            if acts.count >= 3 { break }
        }
        if acts.isEmpty {
            acts = [MemoryAction(text: "睡前用 1 分钟回看今天的时间线"),
                    MemoryAction(text: "把明天最重要的一件事写下来")]
        }
        let summary: String
        if sorted.isEmpty {
            summary = "今天还没有录音。开始之后，这里会自动出现一条按时间排好的记忆线，不需要你手写日记。"
        } else {
            let first = sorted.first!.timeText
            let last = sorted.last!.timeText
            summary = "今天从 \(first) 到 \(last)，一共留下 \(sorted.count) 段有效记忆，累计 \(day.effectiveText)。\(day.segments.first(where: { $0.important })?.transcript ?? "整体节奏平稳，没有明显需要立刻处理的事。")"
        }
        return Result(summary: summary, keywords: keyword, highlights: highs, actions: acts)
    }

    static func remote(_ day: MemoryDay) async -> Result? {
        let text = day.segments.prefix(30).map {
            "[\($0.timeText)] \($0.transcript)"
        }.joined(separator: "\n")
        guard !text.isEmpty else { return nil }
        let prompt = """
        你是 Persist 的记忆整理助手。根据下面这一天的录音转写，输出严格 JSON：
        {"summary":"80字以内中文总结","keywords":["3个词"],"highlights":[{"time":"HH:mm","title":"6字内","detail":"30字内","tag":"2字"}],"actions":[{"text":"一条具体待办"}]}
        不要输出 JSON 以外的任何文字。只根据转写，不要编造。
        转写：
        \(text)
        """
        do {
            let answer = try await AIClient.shared.chat([
                AIMsg(role: "system", text: "你是一个只输出 JSON 的中文记忆整理助手。"),
                AIMsg(role: "user", text: prompt)
            ])
            guard let start = answer.firstIndex(of: "{"),
                  let end = answer.lastIndex(of: "}") else { return nil }
            let json = String(answer[start...end])
            guard let data = json.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            let summary = obj["summary"] as? String ?? day.summary
            let kws = obj["keywords"] as? [String] ?? day.keywords
            var hs: [MemoryHighlight] = []
            if let raw = obj["highlights"] as? [[String: Any]] {
                for h in raw.prefix(5) {
                    hs.append(MemoryHighlight(time: h["time"] as? String ?? "",
                                              title: h["title"] as? String ?? "",
                                              detail: h["detail"] as? String ?? "",
                                              tag: h["tag"] as? String ?? "记录"))
                }
            }
            var acts: [MemoryAction] = []
            if let raw = obj["actions"] as? [[String: Any]] {
                for a in raw.prefix(4) {
                    if let t = a["text"] as? String, !t.isEmpty { acts.append(MemoryAction(text: t)) }
                }
            }
            return Result(summary: summary, keywords: kws,
                          highlights: hs.isEmpty ? day.highlights : hs,
                          actions: acts.isEmpty ? day.actions : acts)
        } catch {
            return nil
        }
    }
}
