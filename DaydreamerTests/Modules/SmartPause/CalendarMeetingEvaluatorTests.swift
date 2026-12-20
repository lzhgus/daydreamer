import XCTest
import EventKit
@testable import Daydreamer

final class CalendarMeetingEvaluatorTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func event(_ title: String = "Standup", from: TimeInterval = 0, to: TimeInterval = 1800) -> CalendarEventSnapshot {
        CalendarEventSnapshot(title: title, start: start + from, end: start + to)
    }

    private func current(_ events: [CalendarEventSnapshot], at offset: TimeInterval) -> String? {
        CalendarMeetingEvaluator.currentMeeting(in: events, at: start + offset)?.title
    }

    func test_meeting_isActiveFromStartUntilJustBeforeEnd() {
        XCTAssertNil(current([event()], at: -1))
        XCTAssertEqual(current([event()], at: 0), "Standup")
        XCTAssertEqual(current([event()], at: 1799), "Standup")
        XCTAssertNil(current([event()], at: 1800))
    }

    func test_acceptedAndTentativeInvitations_count() {
        for status in [.accepted, .tentative, .pending, nil] as [EKParticipantStatus?] {
            var invitation = event()
            invitation.participantStatus = status
            XCTAssertNotNil(current([invitation], at: 60))
        }
    }

    func test_ignoredEvents() {
        var allDay = event(), free = event(), declined = event(), canceled = event()
        allDay.isAllDay = true
        free.availability = .free
        declined.participantStatus = .declined
        canceled.isCanceled = true
        let events = [allDay, free, declined, canceled]
        XCTAssertNil(current(events, at: 60))
        XCTAssertNil(CalendarMeetingEvaluator.nextChange(in: events, after: start - 60), "They don't schedule refreshes either")
    }

    func test_overlappingMeetings_reportTheLatestToStart() {
        let events = [event("Short", from: 600, to: 900), event("Long", to: 3600)]
        XCTAssertEqual(current(events, at: 300), "Long")
        XCTAssertEqual(current(events, at: 600), "Short")
        XCTAssertEqual(current(events, at: 900), "Long")
    }

    func test_nextChange_isTheNextStartOrEnd() {
        let events = [event(to: 1800), event(from: 1200, to: 3600)]
        func next(_ offset: TimeInterval) -> TimeInterval? {
            CalendarMeetingEvaluator.nextChange(in: events, after: start + offset)?.timeIntervalSince(start)
        }
        XCTAssertEqual(next(-1), 0)
        XCTAssertEqual(next(0), 1200)
        XCTAssertEqual(next(1200), 1800)
        XCTAssertEqual(next(1800), 3600)
        XCTAssertNil(next(3600))
    }
}
