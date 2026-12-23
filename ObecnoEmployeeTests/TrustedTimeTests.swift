import XCTest
@testable import ObecnoEmployee

private final class FakeMono: MonotonicClocking {
    var value: TimeInterval = 100
    func now() -> TimeInterval { value }
}

@MainActor
final class TrustedTimeTests: XCTestCase {
    func testPunchUsesMonotonicElapsed() {
        let mono = FakeMono()
        let trusted = EmployeeTrustedTime(monotonic: mono)
        trusted.initStore()
        UserDefaults.standard.removeObject(forKey: "trusted_time_state_u1")
        trusted.ensureLogin(userId: "u1", createIfMissing: true)
        let loginWall = trusted.state?.loginAnchor?.wallTime
        XCTAssertNotNil(loginWall)
        mono.value = 160
        let punch = trusted.punchTime()
        let elapsed = punch.timeIntervalSince(loginWall!)
        XCTAssertEqual(elapsed, 60, accuracy: 0.5)
    }
}
