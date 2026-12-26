import XCTest

/// 3.112：PR 时间线、历史逐组重算、周肌群容量、方案口令分享导入的纯逻辑回归。
final class Feature3112Tests: XCTestCase {

    // MARK: - 单动作 PR 突破时间线

    func testPRTimelineOnlyLogsNewBestDays() {
        let inputs = [
            TWPRTimelineInput(date: "2026-12-01", weight: 40, reps: 8, warmup: false),
            TWPRTimelineInput(date: "2026-12-01", weight: 42.5, reps: 6, warmup: false), // e1RM 51，当日最佳
            TWPRTimelineInput(date: "2026-12-08", weight: 40, reps: 8, warmup: false),  // 50.67 < 51，不突破
            TWPRTimelineInput(date: "2026-12-15", weight: 45, reps: 6, warmup: false),  // e1RM 54，突破 +3
            TWPRTimelineInput(date: "2026-12-15", weight: 100, reps: 8, warmup: true),  // 热身忽略
            TWPRTimelineInput(date: "2026-12-20", weight: 0, reps: 8, warmup: false),   // 0 重量忽略
            TWPRTimelineInput(date: "2026-12-22", weight: 80, reps: 31, warmup: false), // 次数超限忽略
            TWPRTimelineInput(date: "2026-12-24", weight: 35, reps: 10, warmup: false)  // e1RM 46.67，不突破
        ]
        let events = TWPRTimeline.events(in: inputs)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events[0].date, "2026-12-01")
        XCTAssertEqual(events[0].weight, 42.5)
        XCTAssertEqual(events[0].reps, 6)
        XCTAssertTrue(events[0].isFirst)
        XCTAssertEqual(events[0].delta, 0, accuracy: 0.0001)
        XCTAssertEqual(events[1].date, "2026-12-15")
        XCTAssertEqual(events[1].weight, 45)
        XCTAssertFalse(events[1].isFirst)
        XCTAssertEqual(events[1].e1rm, 54, accuracy: 0.0001)
        XCTAssertEqual(events[1].delta, 3.0, accuracy: 0.0001)
    }

    func testPRTimelineEmptyForInvalidSets() {
        let events = TWPRTimeline.events(in: [
            TWPRTimelineInput(date: "2026-12-01", weight: 20, reps: 10, warmup: true),
            TWPRTimelineInput(date: "2026-12-02", weight: 0, reps: 10, warmup: false),
            TWPRTimelineInput(date: "", weight: 40, reps: 8, warmup: false)
        ])
        XCTAssertTrue(events.isEmpty)
    }

    // MARK: - 历史逐组重算

    func testSessionMathRecalculatesDerivedTotals() {
        let d = TWSessionMath.derived(from: [
            TWSessionSetInput(move: "杠铃平板卧推", weight: 40, reps: 8, warmup: false),
            TWSessionSetInput(move: "杠铃平板卧推", weight: 42.5, reps: 6, warmup: false),
            TWSessionSetInput(move: "空杠", weight: 20, reps: 10, warmup: true),
            TWSessionSetInput(move: "杠铃划船", weight: 35, reps: 10, warmup: false)
        ])
        XCTAssertEqual(d.sets, 3)
        XCTAssertEqual(d.warmupSets, 1)
        XCTAssertEqual(d.tonnage, 925, accuracy: 0.0001)
        XCTAssertEqual(d.moves, 2)
        XCTAssertEqual(d.moveNames, ["杠铃平板卧推", "杠铃划船"])
    }

    func testSessionMathSkipsZeroRepsAndDedupesMoves() {
        let d = TWSessionMath.derived(from: [
            TWSessionSetInput(move: "硬拉", weight: 60, reps: 5, warmup: false),
            TWSessionSetInput(move: "硬拉", weight: 60, reps: 0, warmup: false),
            TWSessionSetInput(move: "硬拉", weight: 0, reps: 5, warmup: false),
            TWSessionSetInput(move: "硬拉", weight: 65, reps: 5, warmup: false)
        ])
        XCTAssertEqual(d.sets, 2)
        XCTAssertEqual(d.tonnage, 625, accuracy: 0.0001)
        XCTAssertEqual(d.moves, 1)
        XCTAssertEqual(d.moveNames, ["硬拉"])
    }

    // MARK: - 周肌群容量与弱项

    func testMuscleBalanceRowsAndWeakOrder() {
        let done = ["胸": 12, "背": 6, "腿": 20, "肩": 0, "手臂": 3, "核心": 8]
        let days = ["胸": 1, "背": 5, "腿": 0, "手臂": 2]
        let rows = TWMuscleBalance.rows(done: done, days: days)
        XCTAssertEqual(rows.map(\.group), ["胸", "背", "腿", "肩", "手臂", "核心"])
        XCTAssertEqual(rows[0].status, .onTarget)
        XCTAssertEqual(rows[1].status, .low)
        XCTAssertEqual(rows[1].remaining, 8)
        XCTAssertEqual(rows[1].target, 14)
        XCTAssertEqual(rows[2].status, .over)
        XCTAssertEqual(rows[3].status, .empty)
        XCTAssertEqual(rows[4].status, .low)
        XCTAssertEqual(rows[5].status, .onTarget)
        XCTAssertTrue(rows[1].isStale)

        let weak = TWMuscleBalance.weakPoints(done: done, days: days, limit: 3)
        XCTAssertEqual(weak.map(\.group), ["肩", "背", "手臂"])
        XCTAssertEqual(weak[0].gap, 10)
        XCTAssertTrue(weak[1].line.contains("还差 8 组"))
        XCTAssertEqual(TWMuscleBalance.summary(done: done, days: days),
                       "本周 49/68 组 · 优先补肩：还差 10 组，本周还没练")
    }

    func testMuscleBalanceAllOnTargetHasNoWeakPoints() {
        let done = ["胸": 12, "背": 14, "腿": 16, "肩": 10, "手臂": 8, "核心": 8]
        let rows = TWMuscleBalance.rows(done: done)
        XCTAssertTrue(rows.allSatisfy { $0.status == .onTarget })
        XCTAssertTrue(TWMuscleBalance.weakPoints(done: done).isEmpty)
        XCTAssertEqual(TWMuscleBalance.summary(done: done), "本周 68/68 组 · 各肌群都达标")
    }

    // MARK: - 方案分享口令

    private func samplePlan() -> PlanTemplate {
        PlanTemplate(
            name: "宿舍哑铃 4 天",
            tag: "自定义",
            level: "中级",
            daysPerWeek: 4,
            cycle: "每周 4 次",
            summary: "宿舍也能练",
            progression: "做满就加 2.5kg",
            days: [
                PlanDay(title: "推日", focus: "胸肩", items: [
                    PlanItem(name: "哑铃卧推", sets: "4 组", reps: "8–12", rest: "90 秒"),
                    PlanItem(name: "侧平举", sets: "3 组", reps: "12–15", rest: "60 秒")
                ]),
                PlanDay(title: "拉日", focus: "背", items: [
                    PlanItem(name: "哑铃划船", sets: "4 组", reps: "10", rest: "75 秒", restSec: 75)
                ])
            ]
        )
    }

    func testPlanShareRoundTripAndCustomWeights() {
        let plan = samplePlan()
        let payload = TWPlanShare.payload(from: plan, weights: [["22.5", ""], ["18"]])
        XCTAssertEqual(payload.days[0].items[0].sets, 4)
        XCTAssertEqual(payload.days[0].items[0].restSec, 90)
        XCTAssertEqual(payload.days[0].items[0].weight, "22.5")
        XCTAssertEqual(payload.days[1].items[0].restSec, 75)
        let code = TWPlanShare.encode(payload)
        XCTAssertTrue(code.hasPrefix("PST1."))
        XCTAssertFalse(code.contains("="), "口令使用无填充 Base64URL")

        let decoded = try? TWPlanShare.decode(code)
        XCTAssertEqual(decoded?.name, "宿舍哑铃 4 天")
        XCTAssertEqual(decoded?.days.count, 2)
        XCTAssertEqual(decoded?.daysPerWeek, 4)
        XCTAssertEqual(decoded?.days[0].title, "推日")
        XCTAssertEqual(decoded?.days[0].items[0].name, "哑铃卧推")
        XCTAssertEqual(decoded?.days[0].items[0].sets, 4)
        XCTAssertEqual(decoded?.days[0].items[0].reps, "8–12")
        XCTAssertEqual(decoded?.days[0].items[0].restSec, 90)
        XCTAssertEqual(decoded?.days[0].items[0].weight, "22.5")
        XCTAssertEqual(decoded?.days[1].items[0].weight, "18")

        // 首尾空白与换行不影响解析
        let messy = "  " + String(code.prefix(20)) + "\n" + String(code.dropFirst(20)) + "  \n"
        XCTAssertEqual(try? TWPlanShare.decode(messy), decoded)
    }

    func testPlanShareErrors() {
        XCTAssertThrowsError(try TWPlanShare.decode("   ")) { e in
            XCTAssertEqual(e as? TWPlanShareError, .empty)
        }
        XCTAssertThrowsError(try TWPlanShare.decode("not-a-plan")) { e in
            XCTAssertEqual(e as? TWPlanShareError, .invalidPrefix)
        }
        XCTAssertThrowsError(try TWPlanShare.decode("PST1.@@@")) { e in
            XCTAssertEqual(e as? TWPlanShareError, .corrupted)
        }
        var badVersion = TWPlanShare.payload(from: samplePlan())
        badVersion.formatVersion = 2
        let futureCode = TWPlanShare.encode(badVersion)
        XCTAssertThrowsError(try TWPlanShare.decode(futureCode)) { e in
            XCTAssertEqual(e as? TWPlanShareError, .unsupportedVersion(2))
        }
        var emptyDays = TWPlanShare.payload(from: samplePlan())
        emptyDays.days = []
        XCTAssertThrowsError(try TWPlanShare.decode(TWPlanShare.encode(emptyDays))) { e in
            XCTAssertEqual(e as? TWPlanShareError, .noDays)
        }
    }

    func testPlanShareParsingHelpersAndSanitize() {
        XCTAssertEqual(TWPlanShare.setsNumber("3 组"), 3)
        XCTAssertEqual(TWPlanShare.setsNumber("12组"), 12)
        XCTAssertEqual(TWPlanShare.setsNumber("无效", fallback: 4), 4)
        XCTAssertEqual(TWPlanShare.setsNumber("0 组"), 1)
        XCTAssertEqual(TWPlanShare.restSeconds("90 秒"), 90)
        XCTAssertEqual(TWPlanShare.restSeconds("75"), 75)
        XCTAssertEqual(TWPlanShare.restSeconds("5 秒"), 10)
        XCTAssertEqual(TWPlanShare.restSeconds("999 秒"), 300)

        var messy = TWPlanShare.payload(from: samplePlan())
        messy.name = "   "
        messy.days[0].items[0].name = "   "
        messy.days[0].items[0].sets = 99
        messy.days[0].items[0].restSec = 1
        let cleaned = try? TWPlanShare.sanitize(messy)
        XCTAssertEqual(cleaned?.name, "分享方案")
        XCTAssertEqual(cleaned?.days[0].items.count, 1, "空动作名应被丢弃")
        XCTAssertEqual(cleaned?.days[0].items[0].sets, 12)
        XCTAssertEqual(cleaned?.days[0].items[0].restSec, 10)
    }
}
