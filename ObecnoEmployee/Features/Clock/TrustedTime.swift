import Foundation

protocol MonotonicClocking {
    func now() -> TimeInterval
}

struct SystemMonotonicClock: MonotonicClocking {
    func now() -> TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }
}

struct WallClock {
    func now() -> Date { Date() }
}

struct TimeAnchor: Codable, Equatable {
    var wallTime: Date
    var monoTime: TimeInterval
}

struct TrustedTimeState: Codable, Equatable {
    var sessionId: String
    var loginAnchor: TimeAnchor?
    var appOpenAnchor: TimeAnchor?
    var appCloseAnchor: TimeAnchor?
    var endedByReboot: Bool
    var appOpenAnchors: [TimeAnchor]? = nil
    var appCloseAnchors: [TimeAnchor]? = nil
    var lastObservedMonotonic: TimeInterval? = nil
    var sessionActive: Bool? = nil
}

final class TrustedTimeStore {
    private let defaults = UserDefaults.standard
    private var userId: String

    init(userId: String) {
        self.userId = userId
    }

    private var key: String { "trusted_time_state_\(userId)" }

    func load() -> TrustedTimeState? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(TrustedTimeState.self, from: data)
    }

    func save(_ state: TrustedTimeState) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: key)
        }
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }

    func rebind(userId: String) {
        self.userId = userId
    }
}

@MainActor
@Observable
final class EmployeeTrustedTime {
    private let monotonic: MonotonicClocking
    private let wall = WallClock()
    private var store: TrustedTimeStore
    private(set) var state: TrustedTimeState?
    private(set) var attachedUserId: String?
    private(set) var ready = false
    var onRebootSessionEnded: ((String) -> Void)?

    init(monotonic: MonotonicClocking = SystemMonotonicClock()) {
        self.monotonic = monotonic
        self.store = TrustedTimeStore(userId: "_none")
    }

    func initStore() {
        state = store.load()
        ready = true
    }

    func ensureLogin(userId: String, createIfMissing: Bool = true) {
        if attachedUserId != userId {
            store.rebind(userId: userId)
            attachedUserId = userId
            state = store.load() ?? TrustedTimeState(
                sessionId: "emp_\(userId)",
                loginAnchor: nil,
                appOpenAnchor: nil,
                appCloseAnchor: nil,
                endedByReboot: false
            )
        }

        detectRebootIfNeeded()

        if state?.loginAnchor == nil, createIfMissing {
            let anchor = TimeAnchor(wallTime: wall.now(), monoTime: monotonic.now())
            state?.loginAnchor = anchor
            state?.appOpenAnchor = anchor
            state?.appOpenAnchors = [anchor]
            state?.sessionActive = true
            persist()
        } else if state?.loginAnchor != nil {
            state?.sessionActive = true
            persist()
        }
    }

    func captureAppOpen() {
        detectRebootIfNeeded()
        let anchor = TimeAnchor(wallTime: wall.now(), monoTime: monotonic.now())
        state?.appOpenAnchor = anchor
        var opens = state?.appOpenAnchors ?? []
        opens.append(anchor)
        if opens.count > 40 { opens.removeFirst(opens.count - 40) }
        state?.appOpenAnchors = opens
        persist()
    }

    func captureAppClose() {
        let anchor = TimeAnchor(wallTime: wall.now(), monoTime: monotonic.now())
        state?.appCloseAnchor = anchor
        var closes = state?.appCloseAnchors ?? []
        closes.append(anchor)
        if closes.count > 40 { closes.removeFirst(closes.count - 40) }
        state?.appCloseAnchors = closes
        persist()
    }

    /// Punch timestamp = login wall + monotonic elapsed since login mono.
    func punchTime() -> Date {
        detectRebootIfNeeded()
        guard let login = state?.loginAnchor else { return wall.now() }
        let elapsed = max(0, monotonic.now() - login.monoTime)
        return login.wallTime.addingTimeInterval(elapsed)
    }

    /// Flutter `clockChanged` — wall vs monotonic elapsed diverged by more than 2 minutes.
    func clockChanged() -> Bool {
        detectRebootIfNeeded()
        guard let login = state?.loginAnchor else { return false }
        let wallElapsed = wall.now().timeIntervalSince(login.wallTime)
        let monoElapsed = max(0, monotonic.now() - login.monoTime)
        return ClockChangeDetect.changed(wallElapsed: wallElapsed, monoElapsed: monoElapsed)
    }

    /// Flutter `EmployeeTrustedTime.displayNow` — face clock uses trusted time.
    func displayNow() -> Date { punchTime() }

    /// Flutter `canPunch` — blocked after reboot / missing login anchor.
    var canPunch: Bool {
        detectRebootIfNeeded()
        guard let state, state.loginAnchor != nil else { return false }
        return !state.endedByReboot
    }

    var sessionEndedByReboot: Bool {
        state?.endedByReboot == true
    }

    func clear() {
        store.clear()
        state = nil
        attachedUserId = nil
    }

    private func detectRebootIfNeeded() {
        guard let login = state?.loginAnchor else { return }
        // If uptime is less than elapsed since login mono, device likely rebooted.
        let uptime = monotonic.now()
        let lastObserved = state?.lastObservedMonotonic
        if uptime + 1 < login.monoTime || (lastObserved != nil && uptime + 1 < lastObserved!) {
            state?.endedByReboot = true
            state?.sessionActive = false
            persist()
            onRebootSessionEnded?("Session ended after device restart. Please sign in again.")
        }
    }

    private func persist() {
        guard var current = state else { return }
        current.lastObservedMonotonic = monotonic.now()
        state = current
        store.save(current)
    }
}
