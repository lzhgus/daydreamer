import AppKit
import Combine
import Defaults

struct OfficeHours: Equatable {
    var isEnabled = false
    var startHour = 9
    /// At or before `startHour` means the period ends the next day.
    var endHour = 18
    /// Days a period starts on, in Calendar numbering (1 = Sunday).
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]

    static func fromSettings() -> OfficeHours {
        OfficeHours(
            isEnabled: Defaults[.officeHoursEnabled],
            startHour: Defaults[.officeHoursStartHour],
            endHour: Defaults[.officeHoursEndHour],
            weekdays: Set(Defaults[.officeHoursWeekdays])
        )
    }

    /// The working period `date` falls in. The end is exclusive.
    func period(containing date: Date, calendar: Calendar) -> DateInterval? {
        periods(around: date, dayOffsets: -1...0, calendar: calendar).first { $0.start <= date && date < $0.end }
    }

    /// The next time a working period starts or ends.
    func nextTransition(after date: Date, calendar: Calendar) -> Date? {
        periods(around: date, dayOffsets: -1...7, calendar: calendar)
            .flatMap { [$0.start, $0.end] }
            .filter { $0 > date }
            .min()
    }

    private func periods(around date: Date, dayOffsets: ClosedRange<Int>, calendar: Calendar) -> [DateInterval] {
        let today = calendar.startOfDay(for: date)
        return dayOffsets.compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  weekdays.contains(calendar.component(.weekday, from: day)),
                  let endDay = calendar.date(byAdding: .day, value: endHour <= startHour ? 1 : 0, to: day),
                  let start = calendar.date(bySettingHour: startHour, minute: 0, second: 0, of: day),
                  let end = calendar.date(bySettingHour: endHour, minute: 0, second: 0, of: endDay),
                  start < end
            else { return nil }
            return DateInterval(start: start, end: end)
        }
    }
}

/// Tells when the timer should run by office hours, and when that may have changed.
/// Event-driven: a one-shot timer fires at the next boundary.
final class OfficeHoursScheduler {
    enum Status: Equatable {
        case disabled
        case open
        case closed
        /// Within office hours, but the user stopped the timer during this period.
        case stoppedByUser
    }

    /// Called when `status` may have changed.
    var onChange: (() -> Void)?

    private let now: () -> Date
    private let calendar: Calendar
    private let hours: () -> OfficeHours
    private var stoppedAt: Date?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    init(
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .autoupdatingCurrent,
        hours: @escaping () -> OfficeHours = OfficeHours.fromSettings
    ) {
        self.now = now
        self.calendar = calendar
        self.hours = hours
    }

    var status: Status {
        let hours = hours()
        guard hours.isEnabled else { return .disabled }
        guard let period = hours.period(containing: now(), calendar: calendar) else { return .closed }
        if let stoppedAt, stoppedAt >= period.start { return .stoppedByUser }
        return .open
    }

    func userStoppedTimer() { stoppedAt = now() }
    func userStartedTimer() { stoppedAt = nil }

    func start() {
        let settings = Defaults.publisher(
            keys: .officeHoursEnabled, .officeHoursStartHour, .officeHoursEndHour, .officeHoursWeekdays,
            options: []
        )
        // Timers don't advance during sleep, and the clock or time zone can change under them.
        let system = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .merge(
                with: NotificationCenter.default.publisher(for: .NSSystemClockDidChange),
                NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)
            )
            .map { _ in () }
        settings.merge(with: system)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.refresh() }
            .store(in: &cancellables)
        refresh()
    }

    private func refresh() {
        timer?.invalidate()
        timer = nil
        let hours = hours()
        if hours.isEnabled, let next = hours.nextTransition(after: now(), calendar: calendar) {
            let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in self?.refresh() }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        onChange?()
    }
}
