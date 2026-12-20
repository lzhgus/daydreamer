import XCTest
@testable import Daydreamer

final class StatsStoreTests: XCTestCase {
    private let timeZone = TimeZone(identifier: "America/Los_Angeles")!
    private var store: StatsStore!

    override func setUp() { store = StatsStore(path: ":memory:", timeZone: timeZone) }

    private func date(day: Int = 10, hour: Int, minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    /// One event per minute, the last one ending `minutes` after `start`.
    private func recordActivity(minutes: Int, from start: Date) {
        for minute in 1...minutes {
            store.record(.activeMinute, duration: 60, at: start.addingTimeInterval(Double(minute) * 60))
        }
    }

    func test_emptyDay_hasNoScore() {
        let stats = store.dailyStats(for: date(hour: 12))
        XCTAssertEqual(stats, DailyStats(date: date(hour: 0)))
        XCTAssertNil(stats.screenScore)
    }

    func test_countsEachKindOfEvent() {
        recordActivity(minutes: 3, from: date(hour: 9))
        let counts: [(StatsStore.EventKind, Int)] = [(.breakTaken, 1), (.naturalBreak, 2), (.breakSkipped, 3), (.postpone, 4), (.nudgeDone, 5)]
        for (kind, count) in counts {
            for _ in 0..<count { store.record(kind, at: date(hour: 10)) }
        }
        let stats = store.dailyStats(for: date(hour: 23))
        XCTAssertEqual(stats.activeSeconds, 180)
        XCTAssertEqual(stats.breaksTaken, 1)
        XCTAssertEqual(stats.naturalBreaks, 2)
        XCTAssertEqual(stats.breaksSkipped, 3)
        XCTAssertEqual(stats.postponeCount, 4)
    }

    func test_daysSplitAtLocalMidnight() {
        store.record(.breakTaken, at: date(day: 10, hour: 23, minute: 59))
        store.record(.breakTaken, at: date(day: 11, hour: 0))
        XCTAssertEqual(store.dailyStats(for: date(day: 10, hour: 1)).breaksTaken, 1)
        XCTAssertEqual(store.dailyStats(for: date(day: 11, hour: 1)).breaksTaken, 1)
    }

    func test_streak_endsWithARestButNotWithASkip() {
        recordActivity(minutes: 20, from: date(hour: 9))
        store.record(.breakSkipped, at: date(hour: 9, minute: 20))
        recordActivity(minutes: 10, from: date(hour: 9, minute: 20))
        store.record(.breakTaken, at: date(hour: 9, minute: 31))
        recordActivity(minutes: 25, from: date(hour: 9, minute: 31))
        XCTAssertEqual(store.dailyStats(for: date(hour: 12)).longestStreakSeconds, 30 * 60)
    }

    func test_streak_endsWithALongGap() {
        recordActivity(minutes: 20, from: date(hour: 9))
        recordActivity(minutes: 5, from: date(hour: 9, minute: 25)) // a short gap continues it
        recordActivity(minutes: 10, from: date(hour: 14))
        XCTAssertEqual(store.dailyStats(for: date(hour: 15)).longestStreakSeconds, 25 * 60)
    }

    func test_removeLatest_undoesOnlyTheLastOfItsKind() {
        recordActivity(minutes: 10, from: date(hour: 9))
        store.record(.naturalBreak, at: date(hour: 9, minute: 10))
        store.record(.breakTaken, at: date(hour: 8))
        recordActivity(minutes: 10, from: date(hour: 9, minute: 10))
        store.removeLatest(.naturalBreak)
        let stats = store.dailyStats(for: date(hour: 12))
        XCTAssertEqual(stats.naturalBreaks, 0)
        XCTAssertEqual(stats.breaksTaken, 1)
        XCTAssertEqual(stats.longestStreakSeconds, 20 * 60, "The undone break no longer splits the streak")
    }

    func test_week_hasSevenDaysOldestFirst() {
        // Spans the change to daylight saving time on March 8, 2026.
        store.record(.breakTaken, at: date(day: 3, hour: 12)) // a day too old
        store.record(.breakTaken, at: date(day: 4, hour: 12))
        store.record(.breakSkipped, at: date(day: 10, hour: 12))
        let week = store.weeklyStats(endingOn: date(day: 10, hour: 18))
        XCTAssertEqual(week.map(\.date), (4...10).map { date(day: $0, hour: 0) })
        XCTAssertEqual(week.map(\.breaksTaken), [1, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(week.last?.breaksSkipped, 1)
        XCTAssertNil(week[3].screenScore)
    }

    func test_clear_removesEverythingAndKeepsWorking() {
        store.record(.breakTaken, at: date(hour: 9))
        store.clearAllStats()
        XCTAssertNil(store.dailyStats(for: date(hour: 12)).screenScore)
        store.record(.breakTaken, at: date(hour: 10))
        XCTAssertEqual(store.dailyStats(for: date(hour: 12)).breaksTaken, 1)
    }

    func test_fileStore_survivesReopening() throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        var fileStore: StatsStore? = StatsStore(path: path, timeZone: timeZone)
        fileStore?.record(.breakTaken, at: date(hour: 9))
        fileStore?.waitForWrites()
        fileStore = nil
        XCTAssertEqual(StatsStore(path: path, timeZone: timeZone).dailyStats(for: date(hour: 9)).breaksTaken, 1)
    }

    func test_unopenableFile_staysEmpty() {
        let broken = StatsStore(path: "/nonexistent/folder/stats.sqlite", timeZone: timeZone)
        broken.record(.breakTaken, at: date(hour: 9))
        XCTAssertNil(broken.dailyStats(for: date(hour: 9)).screenScore)
    }

    func test_concurrentWrites_areAllRecorded() {
        DispatchQueue.concurrentPerform(iterations: 200) { _ in store.record(.breakTaken, at: date(hour: 9)) }
        XCTAssertEqual(store.dailyStats(for: date(hour: 9)).breaksTaken, 200)
    }

    func test_screenScore_boundaries() {
        func score(_ rests: Int, _ skips: Int, minutes: Double) -> Int {
            DailyStats.screenScore(rests: rests, skips: skips, longestStreak: minutes * 60)
        }
        XCTAssertEqual(score(0, 0, minutes: 5), 100, "Nothing was due yet")
        XCTAssertEqual(score(5, 0, minutes: 30), 100)
        XCTAssertEqual(score(5, 0, minutes: 75), 80)
        XCTAssertEqual(score(5, 0, minutes: 120), 60)
        XCTAssertEqual(score(1, 1, minutes: 30), 70)
        XCTAssertEqual(score(0, 3, minutes: 20), 40)
        XCTAssertEqual(score(0, 3, minutes: 600), 0)
    }
}
