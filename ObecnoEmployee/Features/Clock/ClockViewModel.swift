import Foundation

enum ClockSessionState: String, Equatable {
    case idle
    case checkedIn
    case onBreak
}

/// Flutter `ToastHelper` clock / sync toasts.
enum ClockToastEvent: Equatable {
    case none
    case checkedIn
    case checkedOut
    case breakStarted
    case breakEnded
    case syncing
    case synced
    case syncFailed
    case timeUnavailable
    case error(String)

    var message: String {
        switch self {
        case .none: return ""
        // Visual Flutter clock toasts (user screenshots): “… Successfully”.
        case .checkedIn: return "Checked In Successfully"
        case .checkedOut: return "Checked Out Successfully"
        case .breakStarted: return "Break Started Successfully"
        case .breakEnded: return "Break Ended Successfully"
        case .syncing: return "Syncing"
        case .synced: return "Synced"
        case .syncFailed: return "Sync failed"
        case .timeUnavailable: return "Session has ended. Please login again"
        case .error(let msg): return msg
        }
    }

    var iconName: String? {
        switch self {
        case .checkedIn: return ObecnoAsset.circleCheckDown
        case .checkedOut: return ObecnoAsset.circleCheckUp
        case .breakStarted: return ObecnoAsset.mugHotWhite
        case .breakEnded, .synced: return ObecnoAsset.circleCheckTick
        default: return nil
        }
    }

    var isError: Bool {
        switch self {
        case .syncFailed, .timeUnavailable, .error: return true
        default: return false
        }
    }
}

struct ClockEvent: Identifiable, Equatable, Codable {
    var id: String
    var action: String
    var at: Date
    var location: String?
}

@MainActor
@Observable
final class ClockViewModel {
    private let client: APIClient
    private let queue: AttendanceQueueStore
    private let sync: SyncService
    private let locationService: LocationService
    private let trustedTime: EmployeeTrustedTime
    private let prefs: AppPreferences

    private(set) var sessionState: ClockSessionState = .idle
    /// Flutter `CheckInButton` color tracks status with no tween. Set on tap
    /// so the circle paints the next color before GPS / sync finish.
    private(set) var pendingDisplayState: ClockSessionState?
    private(set) var todayEvents: [ClockEvent] = []
    private(set) var isSubmitting = false
    private(set) var isCoolingDown = false
    private(set) var toastEvent: ClockToastEvent = .none
    private(set) var geofence: GeofenceResult?
    private(set) var liveClock = Date()
    private(set) var deadLetterCount = 0
    private(set) var breakStartedAt: Date?
    private(set) var openSessionStart: Date?
    private(set) var policyRadiusMeters: Int?
    /// Flutter `ClockController.maxBreakDuration` default = 60 minutes.
    private(set) var policyBreakMinutes: Int = 60
    private(set) var sessionEnded = false
    /// AppEnvironment wires reminder reschedule after each punch.
    var onPunchCommitted: (() -> Void)?

    /// Legacy string bridge for callers that only set text errors.
    var statusMessage: String? {
        didSet {
            if let statusMessage, !statusMessage.isEmpty {
                toastEvent = .error(statusMessage)
            }
        }
    }

    /// Button / ripple color source — pending next state while a punch is in flight.
    var displayState: ClockSessionState {
        pendingDisplayState ?? sessionState
    }

    var canInteract: Bool {
        !isSubmitting && !isCoolingDown && trustedTime.canPunch && !sessionEnded
    }

    var breakEndsAt: Date? {
        guard let breakStartedAt, policyBreakMinutes > 0 else { return nil }
        return breakStartedAt.addingTimeInterval(TimeInterval(policyBreakMinutes * 60))
    }

    var workingElapsed: TimeInterval {
        guard let start = openSessionStart ?? todayEvents.first(where: { $0.action == AttendanceAction.checkIn })?.at else {
            return 0
        }
        if let out = todayEvents.last(where: { $0.action == AttendanceAction.checkOut })?.at,
           sessionState == .idle {
            return max(0, out.timeIntervalSince(start))
        }
        return max(0, liveClock.timeIntervalSince(start))
    }

    private var tickTask: Task<Void, Never>?
    private var cooldownTask: Task<Void, Never>?

    init(
        client: APIClient = .shared,
        queue: AttendanceQueueStore = .shared,
        sync: SyncService,
        locationService: LocationService = .shared,
        trustedTime: EmployeeTrustedTime,
        prefs: AppPreferences = .shared
    ) {
        self.client = client
        self.queue = queue
        self.sync = sync
        self.locationService = locationService
        self.trustedTime = trustedTime
        self.prefs = prefs
    }

    func start(userId: String) {
        trustedTime.ensureLogin(userId: userId, createIfMissing: true)
        sessionEnded = trustedTime.sessionEndedByReboot
        restoreLocalSession(userId: userId)
        deadLetterCount = queue.deadLetterCount(userId: userId)
        let storedRadius = UserDefaults.standard.integer(forKey: "policy_location_radius_meters")
        if storedRadius > 0 { policyRadiusMeters = storedRadius }
        tickTask?.cancel()
        tickTask = Task {
            while !Task.isCancelled {
                liveClock = trustedTime.displayNow()
                if trustedTime.sessionEndedByReboot {
                    sessionEnded = true
                }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        // Warm GPS cache so the first punch doesn't stall on requestLocation.
        Task { _ = try? await locationService.currentPoint(timeout: 4) }
        Task { await sync.syncPendingData() }
    }

    func stop() {
        tickTask?.cancel()
        tickTask = nil
        cooldownTask?.cancel()
        cooldownTask = nil
    }

    func applyPolicy(from user: AuthUser?) {
        guard let user else { return }
        if let radius = user.permissions.first(where: { $0.key == "location_radius" })
            .flatMap({ Int($0.value ?? "") }), radius > 0 {
            policyRadiusMeters = radius
        }
        // Flutter loads `attendance/break_time` then falls back to 60m default.
        let breakKeys = ["break_time", "max_break_duration", "break_duration", "max_break"]
        var found = false
        for key in breakKeys {
            if let minutes = user.permissions.first(where: { $0.key == key })
                .flatMap({ Int($0.value ?? "") }), minutes > 0 {
                policyBreakMinutes = minutes
                found = true
                break
            }
        }
        if !found { policyBreakMinutes = 60 }
    }

    func showSyncing() { toastEvent = .syncing }
    func showSynced(success: Bool) { toastEvent = success ? .synced : .syncFailed }
    func clearToast() { toastEvent = .none }

    func refreshGeofence(office: AuthLocation?, allOffices: [AuthLocation] = []) async {
        do {
            let current = try await locationService.currentPoint()
            // Flutter `OfficeGeofenceMatcher.bestInside` — prefer an office that contains GPS.
            if let best = Self.bestOfficeContaining(current, offices: allOffices, radiusFallback: policyRadiusMeters) {
                geofence = GeofenceHelper.evaluate(
                    current: current,
                    office: best.geoPoint!,
                    radiusMeters: best.radiusMeters ?? policyRadiusMeters
                )
                if prefs.selectedLocationId != best.id {
                    prefs.selectedLocationId = best.id
                }
                return
            }
            guard let office, let point = office.geoPoint else {
                geofence = nil
                return
            }
            geofence = GeofenceHelper.evaluate(
                current: current,
                office: point,
                radiusMeters: office.radiusMeters ?? policyRadiusMeters
            )
        } catch {
            // Don't toast on background refresh — punch path surfaces location errors.
            geofence = nil
        }
    }

    /// Flutter matcher: first/closest assigned office whose radius contains `point`.
    private static func bestOfficeContaining(
        _ point: GeoPoint,
        offices: [AuthLocation],
        radiusFallback: Int?
    ) -> AuthLocation? {
        var best: (AuthLocation, Double)?
        for loc in offices {
            guard let officePoint = loc.geoPoint else { continue }
            let result = GeofenceHelper.evaluate(
                current: point,
                office: officePoint,
                radiusMeters: loc.radiusMeters ?? radiusFallback
            )
            guard result.isInside else { continue }
            if let current = best {
                if result.distanceMeters < current.1 {
                    best = (loc, result.distanceMeters)
                }
            } else {
                best = (loc, result.distanceMeters)
            }
        }
        return best?.0
    }

    func applyPolicyRadius(_ meters: Int?) {
        if let meters, meters > 0 { policyRadiusMeters = meters }
    }

    func checkIn(office: AuthLocation?) {
        punchNow(action: AttendanceAction.checkIn, office: office)
    }

    func checkOut(office: AuthLocation?) {
        punchNow(action: AttendanceAction.checkOut, office: office)
    }

    func startBreak(office: AuthLocation?) {
        punchNow(action: AttendanceAction.breakStart, office: office)
    }

    func endBreak(office: AuthLocation?) {
        punchNow(action: AttendanceAction.breakEnd, office: office)
    }

    /// Kept for call sites that used to prime then `Task { await … }`.
    @discardableResult
    func primeButton(for action: String) -> Bool {
        // No-op visual-only path retired — `punchNow` commits immediately.
        canInteract
    }

    func actionForMainTap() -> String {
        switch sessionState {
        case .idle: return AttendanceAction.checkIn
        case .checkedIn: return AttendanceAction.checkOut
        case .onBreak: return AttendanceAction.breakEnd
        }
    }

    /// Flutter: status (and CheckInButton color) update when the local event is
    /// written. We write that event **synchronously on tap** using a cached GPS
    /// fix, then refresh location + server in the background — so the circle
    /// never waits on a 1s+ location round-trip (see screen recording lag).
    @discardableResult
    func punchNow(action: String, office: AuthLocation?) -> Bool {
        guard canInteract else {
            if sessionEnded || !trustedTime.canPunch {
                toastEvent = .timeUnavailable
            }
            return false
        }
        guard locationService.hasWhenInUse || locationService.cachedPoint != nil else {
            toastEvent = .error("Location permission not granted")
            return false
        }

        let punchAt = trustedTime.punchTime()
        let cached = locationService.cachedPoint
        let payload = AttendancePayload(
            action: action,
            capturedAt: punchAt,
            lat: cached?.lat,
            lon: cached?.lon
        )
        // Flutter stores punch location as `"lat,lon"` (or office name when GPS
        // is missing) so `ResolvedLocationText(onlyKnownLocations:)` can map
        // coords → office name / "Not in … range" on the attendance card.
        let initialLocation: String? = {
            if let cached {
                return "\(cached.lat),\(cached.lon)"
            }
            return office?.name
        }()
        appendLocal(payload, location: initialLocation)
        updateSessionState(for: action, at: punchAt)
        persistLocalSession()
        pendingDisplayState = nil
        isSubmitting = false
        startCooldown()
        onPunchCommitted?()
        // Defer toast so it doesn't ride the same SwiftUI transaction as the
        // button color change (that tween looked like the ~1s lag in the video).
        let toast = successToast(for: action)
        Task { @MainActor in
            toastEvent = toast
        }

        let userId = prefs.sessionUserId
        Task { @MainActor in
            var syncPayload = payload
            if let point = try? await locationService.currentPoint(timeout: 4) {
                syncPayload.lat = point.lat
                syncPayload.lon = point.lon
                if let idx = todayEvents.indices.last,
                   todayEvents[idx].id == payload.requestId {
                    todayEvents[idx].location = "\(point.lat),\(point.lon)"
                    persistLocalSession()
                }
                if let office, let officePoint = office.geoPoint {
                    geofence = GeofenceHelper.evaluate(
                        current: point,
                        office: officePoint,
                        radiusMeters: office.radiusMeters ?? policyRadiusMeters
                    )
                }
            } else if syncPayload.lat == nil {
                toastEvent = .error("Location unavailable — punch saved on device.")
            }

            if NetworkMonitor.shared.isEffectivelyOnline {
                do {
                    _ = try await client.post(APIConstants.Endpoints.attendance, body: syncPayload.toAPIJSON())
                } catch {
                    _ = queue.insert(syncPayload, userId: userId)
                    toastEvent = .error("Saved offline. Will sync when online.")
                }
            } else {
                _ = queue.insert(syncPayload, userId: userId)
                toastEvent = .error("Saved offline. Will sync when online.")
            }
            deadLetterCount = queue.deadLetterCount(userId: userId)
        }
        return true
    }

    private func nextDisplayState(for action: String) -> ClockSessionState {
        switch action {
        case AttendanceAction.checkIn: return .checkedIn
        case AttendanceAction.checkOut: return .idle
        case AttendanceAction.breakStart: return .onBreak
        case AttendanceAction.breakEnd: return .checkedIn
        default: return sessionState
        }
    }

    private func startCooldown() {
        isCoolingDown = true
        cooldownTask?.cancel()
        cooldownTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            isCoolingDown = false
        }
    }

    private func appendLocal(_ payload: AttendancePayload, location: String? = nil) {
        todayEvents.append(
            ClockEvent(
                id: payload.requestId,
                action: payload.action,
                at: payload.capturedAt,
                location: location
            )
        )
    }

    private func updateSessionState(for action: String, at: Date) {
        switch action {
        case AttendanceAction.checkIn:
            sessionState = .checkedIn
            openSessionStart = at
            breakStartedAt = nil
        case AttendanceAction.breakEnd:
            sessionState = .checkedIn
            breakStartedAt = nil
        case AttendanceAction.breakStart:
            sessionState = .onBreak
            breakStartedAt = at
        case AttendanceAction.checkOut:
            sessionState = .idle
            breakStartedAt = nil
            openSessionStart = nil
        default:
            break
        }
    }

    private func successToast(for action: String) -> ClockToastEvent {
        switch action {
        case AttendanceAction.checkIn: return .checkedIn
        case AttendanceAction.checkOut: return .checkedOut
        case AttendanceAction.breakStart: return .breakStarted
        case AttendanceAction.breakEnd: return .breakEnded
        default: return .synced
        }
    }

    private func sessionKey(_ userId: String) -> String { "clock_local_session_\(userId)" }

    private func persistLocalSession() {
        guard let userId = prefs.sessionUserId else { return }
        let payload = LocalClockSession(
            state: sessionState.rawValue,
            events: todayEvents,
            breakStartedAt: breakStartedAt,
            openSessionStart: openSessionStart
        )
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: sessionKey(userId))
        }
    }

    private func restoreLocalSession(userId: String) {
        guard let data = UserDefaults.standard.data(forKey: sessionKey(userId)),
              let payload = try? JSONDecoder().decode(LocalClockSession.self, from: data) else {
            return
        }
        todayEvents = payload.events.filter { Calendar.current.isDateInToday($0.at) }
        sessionState = ClockSessionState(rawValue: payload.state) ?? .idle
        breakStartedAt = payload.breakStartedAt.flatMap { Calendar.current.isDateInToday($0) ? $0 : nil }
        openSessionStart = payload.openSessionStart.flatMap { Calendar.current.isDateInToday($0) ? $0 : nil }
        if todayEvents.isEmpty {
            sessionState = .idle
            breakStartedAt = nil
            openSessionStart = nil
        }
        if sessionState == .onBreak, breakStartedAt == nil {
            breakStartedAt = todayEvents.last(where: { $0.action == AttendanceAction.breakStart })?.at
        }
        if sessionState != .idle, openSessionStart == nil {
            openSessionStart = todayEvents.first(where: { $0.action == AttendanceAction.checkIn })?.at
        }
    }
}

private struct LocalClockSession: Codable {
    var state: String
    var events: [ClockEvent]
    var breakStartedAt: Date?
    var openSessionStart: Date?
}
