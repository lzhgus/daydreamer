import AppKit
import Combine
import EventKit

/// The parts of a calendar event that decide whether it's a meeting. Plain values, so the
/// rules can be tested without calendar access.
struct CalendarEventSnapshot: Equatable {
    var title: String?
    var start: Date
    var end: Date
    var isAllDay = false
    var isCanceled = false
    var availability: EKEventAvailability = .busy
    /// The user's own reply. nil for events without attendees.
    var participantStatus: EKParticipantStatus?
}

enum CalendarMeetingEvaluator {
    static func isMeeting(_ event: CalendarEventSnapshot) -> Bool {
        !event.isAllDay && !event.isCanceled
            && event.availability != .free
            && event.participantStatus != .declined
            && event.start < event.end
    }

    /// The meeting in progress, if any. A meeting's end is exclusive.
    static func currentMeeting(in events: [CalendarEventSnapshot], at date: Date) -> CalendarEventSnapshot? {
        events
            .filter { isMeeting($0) && $0.start <= date && date < $0.end }
            .max { $0.start < $1.start }
    }

    /// The next time a meeting starts or ends.
    static func nextChange(in events: [CalendarEventSnapshot], after date: Date) -> Date? {
        events.filter(isMeeting).flatMap { [$0.start, $0.end] }.filter { $0 > date }.min()
    }
}

enum CalendarAccess {
    static var status: EKAuthorizationStatus { EKEventStore.authorizationStatus(for: .event) }

    /// Shows the system prompt the first time. Only call this when the user turns the feature on.
    static func request() async -> Bool {
        (try? await EKEventStore().requestFullAccessToEvents()) ?? false
    }
}

/// Reports meetings from the user's calendars. Never asks for access itself: without it,
/// the detector stays inactive.
final class CalendarMeetingDetector: ActivityDetector {
    /// How far ahead to look, and so the longest wait between refreshes.
    private static let lookahead: TimeInterval = 12 * 60 * 60

    let activityType: ActivityType = .calendarEvent
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> {
        $currentActivity.eraseToAnyPublisher()
    }

    @Published private var currentActivity: DetectedActivity?
    private var store: EKEventStore?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    func start() {
        guard CalendarAccess.status == .fullAccess else { return }
        let store = EKEventStore()
        self.store = store
        NotificationCenter.default.publisher(for: .EKEventStoreChanged, object: store)
            .merge(
                with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification),
                NotificationCenter.default.publisher(for: .NSSystemClockDidChange)
            )
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        refresh()
    }

    func stop() {
        cancellables.removeAll()
        timer?.invalidate()
        timer = nil
        store = nil
        currentActivity = nil
    }

    private func refresh() {
        guard let store else { return }
        let now = Date()
        let horizon = now.addingTimeInterval(Self.lookahead)
        let events = store.events(matching: store.predicateForEvents(withStart: now, end: horizon, calendars: nil))
            .map(CalendarEventSnapshot.init)

        currentActivity = CalendarMeetingEvaluator.currentMeeting(in: events, at: now).map {
            DetectedActivity(type: .calendarEvent, appName: $0.title, startedAt: $0.start)
        }

        timer?.invalidate()
        let next = min(CalendarMeetingEvaluator.nextChange(in: events, after: now) ?? horizon, horizon)
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

private extension CalendarEventSnapshot {
    init(_ event: EKEvent) {
        self.init(
            title: event.title,
            start: event.startDate,
            end: event.endDate,
            isAllDay: event.isAllDay,
            isCanceled: event.status == .canceled,
            availability: event.availability,
            participantStatus: event.attendees?.first(where: \.isCurrentUser)?.participantStatus
        )
    }
}
