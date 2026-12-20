import Defaults
import Foundation

/// A break at a fixed time of day, such as lunch.
struct PlannedBreak: Codable, Equatable, Identifiable, Defaults.Serializable {
    static let durationRange: ClosedRange<TimeInterval> = 60...7200
    static let workdays: Set<Int> = [2, 3, 4, 5, 6]

    let id: UUID
    let title: String
    let hour: Int
    let minute: Int
    let duration: TimeInterval
    /// Calendar numbering (1 = Sunday).
    let weekdays: Set<Int>
    var isEnabled: Bool

    /// Out-of-range values are clamped.
    init(
        id: UUID = UUID(), title: String = "", hour: Int, minute: Int = 0, duration: TimeInterval = 15 * 60,
        weekdays: Set<Int> = PlannedBreak.workdays, isEnabled: Bool = true
    ) {
        self.id = id
        self.title = title
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
        self.duration = min(max(duration, Self.durationRange.lowerBound), Self.durationRange.upperBound)
        self.weekdays = weekdays.intersection(1...7)
        self.isEnabled = isEnabled
    }

    /// Stored settings can be edited outside the app, so they go through the same clamping.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            title: try container.decode(String.self, forKey: .title),
            hour: try container.decode(Int.self, forKey: .hour),
            minute: try container.decode(Int.self, forKey: .minute),
            duration: try container.decode(TimeInterval.self, forKey: .duration),
            weekdays: try container.decode(Set<Int>.self, forKey: .weekdays),
            isEnabled: try container.decode(Bool.self, forKey: .isEnabled)
        )
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? L10n.string("Planned break") : trimmed
    }

    /// The next start strictly after `date`. Nil when switched off or without any weekday.
    func nextDate(after date: Date, calendar: Calendar) -> Date? {
        guard isEnabled else { return nil }
        return weekdays.compactMap { weekday in
            calendar.nextDate(
                after: date,
                matching: DateComponents(hour: hour, minute: minute, second: 0, weekday: weekday),
                matchingPolicy: .nextTime // a time skipped by daylight saving moves to the next valid one
            )
        }.min()
    }
}
