import Foundation
import SQLite3
import os.log

/// One day of screen use, derived from the recorded events.
struct DailyStats: Equatable, Identifiable {
    /// Start of the day.
    let date: Date
    var activeSeconds: TimeInterval = 0
    var breaksTaken = 0
    var naturalBreaks = 0
    var breaksSkipped = 0
    var postponeCount = 0
    /// Longest screen use without a break.
    var longestStreakSeconds: TimeInterval = 0

    var id: Date { date }
    var restCount: Int { breaksTaken + naturalBreaks }

    /// 0...100, or nil when nothing was recorded that day.
    var screenScore: Int? {
        guard activeSeconds > 0 || restCount + breaksSkipped > 0 else { return nil }
        return Self.screenScore(rests: restCount, skips: breaksSkipped, longestStreak: longestStreakSeconds)
    }

    /// 60% for resting when it was time to, 40% for keeping stretches of screen use short:
    /// full marks up to 30 minutes, none from 2 hours. Postponing costs points through the longer stretch.
    static func screenScore(rests: Int, skips: Int, longestStreak: TimeInterval) -> Int {
        let adherence = rests + skips == 0 ? 1 : Double(rests) / Double(rests + skips)
        let best: TimeInterval = 30 * 60, worst: TimeInterval = 120 * 60
        let streakControl = min(1, max(0, (worst - longestStreak) / (worst - best)))
        return Int((60 * adherence + 40 * streakControl).rounded())
    }
}

/// Screen-use history in a local SQLite file. Nothing ever leaves the Mac.
/// All database access goes through one serial queue, which is what makes it safe to share.
// Note: raw events are kept as-is (about 10 MB a year at most); roll old days up if that matters.
final class StatsStore: @unchecked Sendable {
    enum EventKind: String {
        /// A stretch of screen use that ended at the event's timestamp.
        case activeMinute
        case breakTaken
        case naturalBreak
        case breakSkipped
        case postpone
        case nudgeDone
    }

    /// Without any recorded use for this long (Daydreamer stopped or not running), a streak is over.
    static let maxStreakGap: TimeInterval = 15 * 60

    static let shared = StatsStore(path: defaultPath)

    private static var defaultPath: String {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Daydreamer", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("stats.sqlite").path
    }

    private enum Value {
        case text(String)
        case real(Double)
    }

    private let queue = DispatchQueue(label: "com.awesomemacapp.daydreamer.stats")
    private let log = Logger(subsystem: "com.awesomemacapp.daydreamer", category: "StatsStore")
    private let calendar: Calendar
    /// nil if the file can't be opened. Stats then stay empty and the rest of the app is unaffected.
    private var db: OpaquePointer?

    /// - Parameter path: a file path, or ":memory:" for tests.
    init(path: String, timeZone: TimeZone = .autoupdatingCurrent) {
        // Always Gregorian, so day keys are the same whatever calendar the user prefers.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
        if sqlite3_open(path, &db) != SQLITE_OK {
            log.error("Can't open the stats database")
            sqlite3_close(db)
            db = nil
        }
        queue.sync {
            run("""
                CREATE TABLE IF NOT EXISTS events (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    timestamp REAL NOT NULL,
                    day_key TEXT NOT NULL,
                    kind TEXT NOT NULL,
                    duration_sec REAL NOT NULL DEFAULT 0
                )
                """)
            run("CREATE INDEX IF NOT EXISTS events_by_day ON events (day_key, timestamp)")
        }
    }

    deinit { sqlite3_close(db) }

    // MARK: - Writing

    func record(_ kind: EventKind, duration: TimeInterval = 0, at date: Date = Date()) {
        queue.async { [self] in
            run(
                "INSERT INTO events (timestamp, day_key, kind, duration_sec) VALUES (?, ?, ?, ?)",
                [.real(date.timeIntervalSince1970), .text(dayKey(for: date)), .text(kind.rawValue), .real(duration)]
            )
        }
    }

    /// Take back the last event of a kind, e.g. a natural break the user says wasn't one.
    func removeLatest(_ kind: EventKind) {
        queue.async { [self] in
            run(
                "DELETE FROM events WHERE id = (SELECT id FROM events WHERE kind = ? ORDER BY timestamp DESC, id DESC LIMIT 1)",
                [.text(kind.rawValue)]
            )
        }
    }

    /// Writes are asynchronous; call this before the app quits.
    func waitForWrites() { queue.sync {} }

    func clearAllStats() {
        queue.sync {
            run("DELETE FROM events")
            run("VACUUM") // deleted rows would otherwise linger in the file
        }
    }

    // MARK: - Reading

    func dailyStats(for date: Date) -> DailyStats {
        queue.sync { aggregate(date) }
    }

    /// The seven days up to and including `date`, oldest first. Days without data are included.
    func weeklyStats(endingOn date: Date) -> [DailyStats] {
        queue.sync {
            (-6...0).compactMap { calendar.date(byAdding: .day, value: $0, to: date) }.map(aggregate)
        }
    }

    private func aggregate(_ date: Date) -> DailyStats {
        var stats = DailyStats(date: calendar.startOfDay(for: date))
        var streak: TimeInterval = 0
        var lastActiveEnd = -Double.infinity
        run(
            "SELECT timestamp, kind, duration_sec FROM events WHERE day_key = ? ORDER BY timestamp, id",
            [.text(dayKey(for: date))]
        ) { row in
            let timestamp = sqlite3_column_double(row, 0)
            let duration = sqlite3_column_double(row, 2)
            switch sqlite3_column_text(row, 1).flatMap({ EventKind(rawValue: String(cString: $0)) }) {
            case .activeMinute:
                stats.activeSeconds += duration
                let isContinuous = timestamp - duration - lastActiveEnd <= Self.maxStreakGap
                streak = (isContinuous ? streak : 0) + duration
                lastActiveEnd = timestamp
                stats.longestStreakSeconds = max(stats.longestStreakSeconds, streak)
            case .breakTaken:
                stats.breaksTaken += 1
                streak = 0
            case .naturalBreak:
                stats.naturalBreaks += 1
                streak = 0
            case .breakSkipped: stats.breaksSkipped += 1
            case .postpone: stats.postponeCount += 1
            case .nudgeDone, nil: break
            }
        }
        return stats
    }

    private func dayKey(for date: Date) -> String {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year!, day.month!, day.day!)
    }

    // MARK: - SQLite

    /// Run one statement. Must be called on `queue`.
    private func run(_ sql: String, _ values: [Value] = [], onRow: (OpaquePointer) -> Void = { _ in }) {
        guard let db else { return }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            return logError()
        }
        for (index, value) in zip(Int32(1)..., values) {
            switch value {
            case .real(let number): sqlite3_bind_double(statement, index, number)
            case .text(let text):
                let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self) // SQLITE_TRANSIENT: copy the string
                sqlite3_bind_text(statement, index, text, -1, transient)
            }
        }
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            onRow(statement)
            result = sqlite3_step(statement)
        }
        if result != SQLITE_DONE { logError() }
    }

    private func logError() {
        log.error("Stats query failed: \(String(cString: sqlite3_errmsg(self.db)))")
    }
}
