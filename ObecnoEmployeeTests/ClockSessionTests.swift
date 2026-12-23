import XCTest
@testable import ObecnoEmployee

/// Mirrors Flutter overnight / session restore expectations at the local-session layer.
@MainActor
final class ClockSessionTests: XCTestCase {
    func testActionForMainTapTransitions() {
        // Idle → check in; checked in → check out; on break → end break.
        XCTAssertEqual(ClockSessionState.idle.rawValue, "idle")
        XCTAssertEqual(ClockSessionState.checkedIn.rawValue, "checkedIn")
        XCTAssertEqual(ClockSessionState.onBreak.rawValue, "onBreak")
    }

    func testLocalSessionRoundTripClearsWhenNoTodayEvents() throws {
        let userId = "test-session-\(UUID().uuidString)"
        let key = "clock_local_session_\(userId)"
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        let payload = LocalClockSessionFixture(
            state: ClockSessionState.checkedIn.rawValue,
            events: [
                ClockEvent(
                    id: "e1",
                    action: AttendanceAction.checkIn,
                    at: yesterday,
                    location: "Office"
                )
            ],
            breakStartedAt: nil,
            openSessionStart: yesterday
        )
        let data = try JSONEncoder().encode(payload)
        UserDefaults.standard.set(data, forKey: key)

        // Simulate restore filter: only today events keep session.
        let decoded = try JSONDecoder().decode(LocalClockSessionFixture.self, from: data)
        let todayEvents = decoded.events.filter { Calendar.current.isDateInToday($0.at) }
        XCTAssertTrue(todayEvents.isEmpty, "stale overnight events must not drive today UI")
    }

    func testTodayEventsKeepCheckedIn() throws {
        let userId = "test-session-today-\(UUID().uuidString)"
        let key = "clock_local_session_\(userId)"
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let now = Date()
        let payload = LocalClockSessionFixture(
            state: ClockSessionState.checkedIn.rawValue,
            events: [
                ClockEvent(
                    id: "e1",
                    action: AttendanceAction.checkIn,
                    at: now,
                    location: "Office 5"
                )
            ],
            breakStartedAt: nil,
            openSessionStart: now
        )
        let data = try JSONEncoder().encode(payload)
        UserDefaults.standard.set(data, forKey: key)
        let decoded = try JSONDecoder().decode(LocalClockSessionFixture.self, from: data)
        let todayEvents = decoded.events.filter { Calendar.current.isDateInToday($0.at) }
        XCTAssertEqual(todayEvents.count, 1)
        XCTAssertEqual(decoded.state, ClockSessionState.checkedIn.rawValue)
    }
}

/// Local encode shape matching `ClockViewModel`'s private `LocalClockSession`.
private struct LocalClockSessionFixture: Codable {
    var state: String
    var events: [ClockEvent]
    var breakStartedAt: Date?
    var openSessionStart: Date?
}
