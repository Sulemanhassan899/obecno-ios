import CoreGraphics
import CoreLocation
import CoreMotion
import Foundation

enum ClockSessionState: String, Equatable {
    case idle
    case checkedIn
    case onBreak
}

/// Flutter `CheckInButton` stack: ripple box is `size+80`; Break is
/// `Positioned(bottom/right: size*0.13)` with diameter `size*0.32`.
enum CheckInButtonLayout {
    static func stackSize(size: CGFloat) -> CGFloat { size + 80 }
    static func badgeSize(size: CGFloat) -> CGFloat { size * 0.32 }
    static func badgeInset(size: CGFloat) -> CGFloat { size * 0.13 }

    static func breakBadgeOrigin(size: CGFloat) -> CGPoint {
        let stack = stackSize(size: size)
        let badge = badgeSize(size: size)
        let inset = badgeInset(size: size)
        return CGPoint(x: stack - inset - badge, y: stack - inset - badge)
    }
}

/// Flutter CheckInButton spinner follows `isProcessing`, not the 5s cooldown.
enum ClockButtonLoader {
    static func isVisible(isSubmitting: Bool) -> Bool { isSubmitting }
}

enum PunchPermissionAction: Equatable {
    case punch
    case requestSystem
    case showDeniedDialog
}

/// Clock tap: punch if granted, system dialog if never asked, permission dialog after deny.
enum PunchPermissionGate {
    static func action(
        locationGranted: Bool,
        locationDenied: Bool,
        motionGranted: Bool,
        motionDenied: Bool
    ) -> PunchPermissionAction {
        if locationGranted && motionGranted { return .punch }
        let locationNeedsSystem = !locationGranted && !locationDenied
        let motionNeedsSystem = !motionGranted && !motionDenied
        if locationNeedsSystem || motionNeedsSystem { return .requestSystem }
        if (!locationGranted && locationDenied) || (!motionGranted && motionDenied) {
            return .showDeniedDialog
        }
        return .requestSystem
    }

    @MainActor
    static func current() -> PunchPermissionAction {
        let location = LocationService.shared
        let locationGranted = location.hasWhenInUse || location.cachedPoint != nil
        let locationDenied = location.authorizationStatus == .denied
            || location.authorizationStatus == .restricted
        let motionGranted = MotionPermission.isGranted
        let motionDenied = CMMotionActivityManager.isActivityAvailable()
            && CMMotionActivityManager.authorizationStatus() == .denied
        return action(
            locationGranted: locationGranted,
            locationDenied: locationDenied,
            motionGranted: motionGranted,
            motionDenied: motionDenied
        )
    }
}

/// Flutter `_apiCapturedAtForSession` — overnight checkout/break keep the check-in day.
enum ClockOvernightPunch {
    static func apiCapturedAt(action: String, punchAt: Date, sessionAnchor: Date?) -> Date {
        guard let sessionAnchor else { return punchAt }
        let touchesOpenSession =
            action == AttendanceAction.checkOut
            || action == AttendanceAction.breakStart
            || action == AttendanceAction.breakEnd
        guard touchesOpenSession else { return punchAt }
        let cal = Calendar.current
        if cal.isDate(punchAt, inSameDayAs: sessionAnchor) { return punchAt }
        var day = cal.dateComponents([.year, .month, .day], from: sessionAnchor)
        let time = cal.dateComponents([.hour, .minute, .second, .nanosecond], from: punchAt)
        day.hour = time.hour
        day.minute = time.minute
        day.second = time.second
        day.nanosecond = time.nanosecond
        return cal.date(from: day) ?? punchAt
    }
}

/// Flutter queues network failures only. HTTP 409 is a business conflict, not offline.
enum ClockPunchSyncPolicy {
    static func shouldQueueAsOffline(_ error: Error) -> Bool {
        guard let api = error as? APIError else { return true }
        if case .http(let status, _, _) = api, status == 409 {
            return false
        }
        return true
    }

    /// Flutter `SyncService._isRetryable` — 409/401 are quarantined, not retried.
    static func shouldDeadLetter(_ error: Error) -> Bool {
        guard let api = error as? APIError else { return false }
        if case .unauthorized = api { return true }
        if case .http(let status, _, _) = api, status == 409 || status == 401 {
            return true
        }
        return false
    }

    /// Drop a local punch the API refused so Clock cannot jump Check Out ↔ Break.
    static func shouldRevertLocalPunch(action: String, error: Error) -> Bool {
        guard shouldDeadLetter(error) else { return false }
        return action == AttendanceAction.checkOut
            || action == AttendanceAction.breakStart
            || action == AttendanceAction.breakEnd
            || action == AttendanceAction.checkIn
    }
}

/// Flutter `CheckInButton`: Break badge only while checked in and tappable.
enum ClockBreakBadge {
    static func isVisible(
        state: ClockSessionState,
        canInteract: Bool,
        isOnBreak: Bool,
        isLoading: Bool
    ) -> Bool {
        state == .checkedIn && canInteract && !isOnBreak && !isLoading
    }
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
    var clockChanged: Bool? = nil
    var phoneWallClock: Date? = nil
    var calculatedActualTime: Date? = nil
    var clockDifferenceMs: Int? = nil
    var timeComparison: String? = nil
    var monotonicMs: Int? = nil
    var isValidLocation: Bool? = nil
}

/// Flutter `fetchTodayEvents` — Clock card punches from `/employee/attendance/details`.
enum ClockTodayHydration {
    static func events(fromDetails json: [String: Any], day: Date) -> [ClockEvent] {
        let data = (json["data"] as? [String: Any]) ?? json
        let nested = data["attendance"] as? [String: Any]
        let details = (data["attendance_details"] as? [[String: Any]])
            ?? (data["details"] as? [[String: Any]])
            ?? (nested?["attendance_details"] as? [[String: Any]])
            ?? []
        return events(fromDetails: details, day: day)
    }

    static func events(fromHistory json: [String: Any], day: Date) -> [ClockEvent] {
        let dayKey = dayString(day)
        let maps = dayMaps(from: json)
        guard let item = maps.first(where: { extractDate($0) == dayKey }) ?? maps.first else {
            return []
        }
        if let details = item["attendance_details"] as? [[String: Any]], !details.isEmpty {
            return events(fromDetails: details, day: day)
        }
        var built: [ClockEvent] = []
        if let checkIn = clockTime(
            item["checkin"] ?? item["check_in"] ?? item["check_in_time"] ?? item["first_check_in"] ?? item["clock_in"],
            day: day
        ) {
            built.append(
                ClockEvent(
                    id: "hist-in-\(dayKey)",
                    action: AttendanceAction.checkIn,
                    at: checkIn,
                    location: string(item["check_in_location"] ?? item["current_location"])
                )
            )
        }
        // Flutter `_eventsFromSummarySessions` keeps break punches on the Clock timeline.
        if let breakStart = clockTime(item["breakout"] ?? item["break_out"] ?? item["break_start"], day: day) {
            built.append(
                ClockEvent(
                    id: "hist-breakout-\(dayKey)",
                    action: AttendanceAction.breakStart,
                    at: breakStart,
                    location: string(item["current_location"])
                )
            )
        }
        if let breakEnd = clockTime(item["breakin"] ?? item["break_in"] ?? item["break_end"], day: day) {
            built.append(
                ClockEvent(
                    id: "hist-breakin-\(dayKey)",
                    action: AttendanceAction.breakEnd,
                    at: breakEnd,
                    location: string(item["current_location"])
                )
            )
        }
        if let checkOut = clockTime(
            item["checkout"] ?? item["check_out"] ?? item["check_out_time"] ?? item["last_check_out"] ?? item["clock_out"],
            day: day
        ) {
            built.append(
                ClockEvent(
                    id: "hist-out-\(dayKey)",
                    action: AttendanceAction.checkOut,
                    at: checkOut,
                    location: string(item["check_out_location"] ?? item["current_location"])
                )
            )
        }
        return built.sorted { $0.at < $1.at }
    }

    static func sessionState(from events: [ClockEvent]) -> ClockSessionState {
        // Flutter `AttendanceEngine.compute` — portal overnight punches can sit
        // on the check-in date with an early-morning clock before the open start.
        let sorted = events.sorted { $0.at < $1.at }
        var isCheckedIn = false
        var isOnBreak = false
        var openWorkStart: Date?
        var openBreakStart: Date?
        var orphanEarlyCheckOuts: [Date] = []
        var orphanEarlyBreakEnds: [Date] = []

        func spanEnd(_ start: Date, _ rawEnd: Date) -> Date {
            if rawEnd > start { return rawEnd }
            return Calendar.current.date(byAdding: .day, value: 1, to: rawEnd) ?? rawEnd
        }

        for event in sorted {
            let at = event.at
            switch event.action {
            case AttendanceAction.checkIn:
                isCheckedIn = true
                if let breakStart = openBreakStart, breakStart < at {
                    isOnBreak = true
                    openWorkStart = nil
                } else {
                    openWorkStart = at
                    isOnBreak = false
                    openBreakStart = nil
                }
            case AttendanceAction.checkOut:
                if openWorkStart != nil {
                    openWorkStart = nil
                    isCheckedIn = false
                    isOnBreak = false
                    openBreakStart = nil
                } else if isOnBreak {
                    openBreakStart = nil
                    isOnBreak = false
                    isCheckedIn = false
                } else {
                    orphanEarlyCheckOuts.append(at)
                }
            case AttendanceAction.breakStart:
                openWorkStart = nil
                openBreakStart = at
                isOnBreak = true
            case AttendanceAction.breakEnd:
                if let breakStart = openBreakStart {
                    let end = spanEnd(breakStart, at)
                    openBreakStart = nil
                    openWorkStart = end
                    isOnBreak = false
                    isCheckedIn = true
                } else {
                    orphanEarlyBreakEnds.append(at)
                }
            default:
                break
            }
        }

        if let breakStart = openBreakStart, !orphanEarlyBreakEnds.isEmpty {
            let rawEnd = orphanEarlyBreakEnds.removeLast()
            openBreakStart = nil
            openWorkStart = spanEnd(breakStart, rawEnd)
            isOnBreak = false
            isCheckedIn = true
        }
        if openWorkStart != nil, !orphanEarlyCheckOuts.isEmpty {
            _ = orphanEarlyCheckOuts.removeLast()
            openWorkStart = nil
            isCheckedIn = false
            isOnBreak = false
            openBreakStart = nil
        }

        if isOnBreak { return .onBreak }
        if isCheckedIn { return .checkedIn }
        return .idle
    }

    /// Flutter reconcile fetches yesterday + today so an overnight open break is not dropped.
    static func liveEvents(yesterday: [ClockEvent], today: [ClockEvent]) -> [ClockEvent] {
        merge(local: today, server: yesterday)
    }

    /// Flutter `_mergeWithLocal` — keep unsynced local punches, add missing server punches.
    static func merge(local: [ClockEvent], server: [ClockEvent]) -> [ClockEvent] {
        if server.isEmpty { return local.sorted { $0.at < $1.at } }
        if local.isEmpty { return server.sorted { $0.at < $1.at } }
        var merged = server
        for event in local where !merged.contains(where: { samePunch($0, event) }) {
            merged.append(event)
        }
        return merged.sorted { $0.at < $1.at }
    }

    private static func samePunch(_ a: ClockEvent, _ b: ClockEvent) -> Bool {
        if a.id == b.id { return true }
        guard a.action == b.action else { return false }
        return abs(a.at.timeIntervalSince(b.at)) <= 2
    }

    private static func events(fromDetails details: [[String: Any]], day: Date) -> [ClockEvent] {
        details.compactMap { item -> ClockEvent? in
            guard let action = action(from: item["type"] ?? item["action"] ?? item["event_type"]),
                  let at = clockTime(
                    item["attendance_time"] ?? item["time"] ?? item["datetime"] ?? item["punch_time"],
                    day: day
                  ) else { return nil }
            let id = string(item["id"] ?? item["attendance_detail_id"]) ?? UUID().uuidString
            let location = string(item["current_location"])
                ?? latLon(item["lat"], item["lon"])
            return ClockEvent(id: id, action: action, at: at, location: location)
        }
        .sorted { $0.at < $1.at }
    }

    private static func action(from raw: Any?) -> String? {
        let kind = "\(raw ?? "")"
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
        if kind.contains("check") && kind.contains("out") { return AttendanceAction.checkOut }
        if kind.contains("check") && kind.contains("in") { return AttendanceAction.checkIn }
        if kind == "clockin" || kind == "clock in" { return AttendanceAction.checkIn }
        if kind == "clockout" || kind == "clock out" { return AttendanceAction.checkOut }
        if kind.contains("break") && (kind.contains("out") || kind.contains("start")) {
            return AttendanceAction.breakStart
        }
        if kind.contains("break") && (kind.contains("in") || kind.contains("end")) {
            return AttendanceAction.breakEnd
        }
        return nil
    }

    private static func clockTime(_ raw: Any?, day: Date) -> Date? {
        guard let text = string(raw) else { return nil }
        if let iso = ISO8601DateFormatter().date(from: text) { return iso }
        if let combined = AttendanceFormatters.combine(day: day, clock: text) { return combined }
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        return Calendar.current.date(
            bySettingHour: parts[0],
            minute: parts[1],
            second: parts.count > 2 ? parts[2] : 0,
            of: Calendar.current.startOfDay(for: day)
        )
    }

    private static func dayMaps(from json: [String: Any]) -> [[String: Any]] {
        let data = json["data"]
        if let list = data as? [[String: Any]] { return list }
        if let map = data as? [String: Any] {
            for key in ["history", "attendances", "records", "days"] {
                if let list = map[key] as? [[String: Any]] { return list }
            }
            if let today = map["today_attendance"] as? [String: Any] { return [today] }
            return [map]
        }
        return []
    }

    private static func extractDate(_ item: [String: Any]) -> String? {
        string(item["date"] ?? item["attendance_date"] ?? item["day"]).map { String($0.prefix(10)) }
    }

    private static func dayString(_ day: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: day)
    }

    private static func string(_ raw: Any?) -> String? {
        guard let raw else { return nil }
        let text = "\(raw)".trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "--" { return nil }
        return text
    }

    private static func latLon(_ lat: Any?, _ lon: Any?) -> String? {
        guard let lat = string(lat), let lon = string(lon) else { return nil }
        return "\(lat),\(lon)"
    }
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

    /// Flutter ClockScreen `isLoading: _controller.isProcessing`.
    var showsButtonLoader: Bool {
        ClockButtonLoader.isVisible(isSubmitting: isSubmitting)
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
    private var activeUserId: String?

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
        if activeUserId != userId {
            clearInMemorySession()
        }
        activeUserId = userId
        trustedTime.ensureLogin(userId: userId, createIfMissing: true)
        sessionEnded = trustedTime.sessionEndedByReboot
        restoreLocalSession(userId: userId)
        restoreClockPolicy(userId: userId)
        ensureMaxSessionAutoCheckout()
        deadLetterCount = queue.deadLetterCount(userId: userId)
        let storedRadius = UserDefaults.standard.integer(forKey: "policy_location_radius_meters")
        if storedRadius > 0 { policyRadiusMeters = storedRadius }
        ReminderArmStore.setArmed(true, userId: userId)
        // View model outlives ClockScreen. A cancelled cooldown must not keep
        // Break hidden or punches disabled after the screen starts again.
        cooldownTask?.cancel()
        cooldownTask = nil
        isCoolingDown = false
        tickTask?.cancel()
        tickTask = Task {
            while !Task.isCancelled {
                liveClock = trustedTime.displayNow()
                if trustedTime.sessionEndedByReboot {
                    sessionEnded = true
                }
                ensureMaxSessionAutoCheckout()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        // Warm GPS cache so the first punch doesn't stall on requestLocation.
        Task { _ = try? await locationService.currentPoint(timeout: 4) }
        Task { await sync.syncPendingData() }
    }

    /// Flutter `reconcileWithServer` / `ensureOpenSessionAligned`.
    /// Local restore can miss today's punches; the Clock card needs those events.
    func hydrateTodayFromServer(force: Bool = false) async {
        guard NetworkMonitor.shared.isEffectivelyOnline else { return }
        let today = trustedTime.displayNow()
        let todayEventsFetched = await fetchDayEvents(today)
        var yesterdayEvents: [ClockEvent] = []
        if let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today) {
            yesterdayEvents = await fetchDayEvents(yesterday)
        }
        applyServerToday(
            ClockTodayHydration.liveEvents(yesterday: yesterdayEvents, today: todayEventsFetched),
            force: force
        )
    }

    func applyServerToday(_ events: [ClockEvent], force: Bool = false) {
        guard !events.isEmpty else { return }
        let incoming = events.sorted { $0.at < $1.at }
        // Keep a local punch that has not reached the server yet, but still
        // take server punches the local session is missing (overnight break).
        if force || todayEvents.isEmpty || sessionState == .idle {
            todayEvents = incoming
        } else {
            todayEvents = ClockTodayHydration.merge(local: todayEvents, server: incoming)
        }
        sessionState = ClockTodayHydration.sessionState(from: todayEvents)
        openSessionStart = sessionState == .idle
            ? nil
            : todayEvents.first(where: { $0.action == AttendanceAction.checkIn })?.at
        breakStartedAt = sessionState == .onBreak
            ? todayEvents.last(where: { $0.action == AttendanceAction.breakStart })?.at
            : nil
        persistLocalSession()
    }

    private func fetchDayEvents(_ day: Date) async -> [ClockEvent] {
        let date = Self.apiDayString(day)
        if let json = try? await client.get(
            APIConstants.Endpoints.attendanceDetails,
            query: ["date": date]
        ) {
            let parsed = ClockTodayHydration.events(fromDetails: json, day: day)
            if !parsed.isEmpty { return parsed }
        }
        if let json = try? await client.get(
            APIConstants.Endpoints.attendance,
            query: ["date_from": date, "date_to": date]
        ) {
            return ClockTodayHydration.events(fromHistory: json, day: day)
        }
        return []
    }

    private static func apiDayString(_ day: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: day)
    }

    func stop() {
        tickTask?.cancel()
        tickTask = nil
        cooldownTask?.cancel()
        cooldownTask = nil
        isCoolingDown = false
    }

    func resetForLogout() {
        stop()
        clearInMemorySession()
        activeUserId = nil
        deadLetterCount = 0
        toastEvent = .none
        isSubmitting = false
        sessionEnded = false
        geofence = nil
    }

    var punchPermissionsReady: Bool {
        (locationService.hasWhenInUse || locationService.cachedPoint != nil)
            && MotionPermission.isGranted
    }

    /// Flutter `checkAndRequestPermissions` — location + motion + GPS services.
    func requestPunchPermissions() async -> Bool {
        if !locationService.hasWhenInUse {
            let granted = await locationService.requestWhenInUseAsync()
            if !granted { return false }
        }
        if !MotionPermission.isGranted {
            let motion = await MotionPermission.request()
            if !motion { return false }
        }
        guard CLLocationManager.locationServicesEnabled() else { return false }
        return locationService.hasWhenInUse && MotionPermission.isGranted
    }

    private func clearInMemorySession() {
        sessionState = .idle
        pendingDisplayState = nil
        todayEvents = []
        breakStartedAt = nil
        openSessionStart = nil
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
        if let userId = prefs.sessionUserId ?? activeUserId {
            ClockPolicyStore.save(
                userId: userId,
                workStart: "\(MonthSummary.shiftStartHour):\(MonthSummary.shiftStartMinute)",
                workEnd: "\(MonthSummary.shiftEndHour):\(MonthSummary.shiftEndMinute)",
                graceMinutes: MonthSummary.graceMinutes,
                workingDays: "1,2,3,4,5",
                maxBreakMinutes: policyBreakMinutes
            )
        }
    }

    private func restoreClockPolicy(userId: String) {
        if let snapshot = ClockPolicyStore.load(userId: userId), snapshot.maxBreakMinutes > 0 {
            policyBreakMinutes = snapshot.maxBreakMinutes
        }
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
                persistGeofenceSnapshot(officeName: best.name)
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
            persistGeofenceSnapshot(officeName: office.name)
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

    @discardableResult
    func checkIn(office: AuthLocation?) -> Bool {
        punchNow(action: AttendanceAction.checkIn, office: office)
    }

    @discardableResult
    func checkOut(office: AuthLocation?) -> Bool {
        punchNow(action: AttendanceAction.checkOut, office: office)
    }

    @discardableResult
    func startBreak(office: AuthLocation?) -> Bool {
        punchNow(action: AttendanceAction.breakStart, office: office)
    }

    @discardableResult
    func endBreak(office: AuthLocation?) -> Bool {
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
        if !MotionPermission.isGranted {
            toastEvent = .error("Location and motion permissions are required to record attendance.")
            return false
        }
        if locationService.lastFixIsMocked {
            toastEvent = .error("Fake or mock location detected. Turn off mock location to check in.")
            return false
        }
        if locationService.cachedPoint == nil && locationService.lastLocation == nil {
            toastEvent = .error("Unable to get your location. Please try again.")
            return false
        }

        // Flutter `_setProcessing(true)` — spinner on the circle while the punch runs.
        isSubmitting = true
        let punchAt = trustedTime.punchTime()
        let sessionAnchor = openSessionStart
            ?? todayEvents.first(where: { $0.action == AttendanceAction.checkIn })?.at
        let previousEvents = todayEvents
        let previousState = sessionState
        let previousBreakStartedAt = breakStartedAt
        let previousOpenSessionStart = openSessionStart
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
        appendLocal(payload, location: initialLocation, clockChanged: trustedTime.clockChanged())
        updateSessionState(for: action, at: punchAt)
        persistReminderRuntime()
        persistLocalSession()
        pendingDisplayState = nil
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
            syncPayload.capturedAt = ClockOvernightPunch.apiCapturedAt(
                action: action,
                punchAt: punchAt,
                sessionAnchor: sessionAnchor
            )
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
                    if ClockPunchSyncPolicy.shouldQueueAsOffline(error) {
                        _ = queue.insert(syncPayload, userId: userId)
                        toastEvent = .error("Saved offline. Will sync when online.")
                    } else {
                        if ClockPunchSyncPolicy.shouldRevertLocalPunch(action: action, error: error) {
                            todayEvents = previousEvents
                            sessionState = previousState
                            breakStartedAt = previousBreakStartedAt
                            openSessionStart = previousOpenSessionStart
                            persistLocalSession()
                            persistReminderRuntime()
                        }
                        let message = (error as? APIError)?.errorDescription ?? error.localizedDescription
                        toastEvent = .error(message)
                        // Flutter `_forceServerLiveSessionIfStillOpenLocally` after a refused checkout.
                        if action == AttendanceAction.checkOut {
                            await hydrateTodayFromServer(force: true)
                        } else {
                            await hydrateTodayFromServer()
                        }
                    }
                }
            } else {
                _ = queue.insert(syncPayload, userId: userId)
                toastEvent = .error("Saved offline. Will sync when online.")
            }
            deadLetterCount = queue.deadLetterCount(userId: userId)
            isSubmitting = false
        }
        // Flutter `_processingMaxHold` — never leave the circle spinning.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if isSubmitting { isSubmitting = false }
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

    func startCooldown() {
        isCoolingDown = true
        cooldownTask?.cancel()
        cooldownTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            isCoolingDown = false
        }
    }

    private func appendLocal(
        _ payload: AttendancePayload,
        location: String? = nil,
        clockChanged: Bool = false
    ) {
        var event = ClockEvent(
            id: payload.requestId,
            action: payload.action,
            at: payload.capturedAt,
            location: location,
            clockChanged: clockChanged
        )
        event.phoneWallClock = Date()
        event.calculatedActualTime = payload.capturedAt
        event.isValidLocation = true
        if let login = trustedTime.state?.loginAnchor {
            let wallElapsed = Date().timeIntervalSince(login.wallTime)
            let monoElapsed = max(0, ProcessInfo.processInfo.systemUptime - login.monoTime)
            event.clockDifferenceMs = Int((wallElapsed - monoElapsed) * 1000)
            event.timeComparison = clockChanged ? "mismatch" : "match"
            event.monotonicMs = Int(monoElapsed * 1000)
        }
        todayEvents.append(event)
    }

    private func persistGeofenceSnapshot(officeName: String?) {
        guard let userId = prefs.sessionUserId ?? activeUserId else { return }
        let inRange = geofence?.isInside ?? false
        ClockPolicyStore.saveGeofence(
            userId: userId,
            isInRange: inRange,
            locationName: officeName ?? ""
        )
    }

    private func persistReminderRuntime() {
        guard let userId = prefs.sessionUserId else { return }
        let day = dayKey(Date())
        let status: String = {
            switch sessionState {
            case .idle: return todayEvents.contains(where: { $0.action == AttendanceAction.checkOut }) ? "checked_out" : "not_started"
            case .checkedIn: return "checked_in"
            case .onBreak: return "on_break"
            }
        }()
        ReminderOfflineStore.shared.replaceDayState(
            userId: userId,
            date: day,
            clockStatus: status,
            firstCheckIn: todayEvents.first(where: { $0.action == AttendanceAction.checkIn }).map { ISO8601DateFormatter().string(from: $0.at) },
            lastCheckOut: todayEvents.last(where: { $0.action == AttendanceAction.checkOut }).map { ISO8601DateFormatter().string(from: $0.at) },
            breakStart: todayEvents.last(where: { $0.action == AttendanceAction.breakStart }).map { ISO8601DateFormatter().string(from: $0.at) },
            breakEnd: todayEvents.last(where: { $0.action == AttendanceAction.breakEnd }).map { ISO8601DateFormatter().string(from: $0.at) }
        )
        let punches = todayEvents.map { event -> (kind: String, punchedAt: String) in
            let kind: String = {
                switch event.action {
                case AttendanceAction.checkIn: return "checkIn"
                case AttendanceAction.checkOut: return "checkOut"
                case AttendanceAction.breakStart: return "breakStart"
                case AttendanceAction.breakEnd: return "breakEnd"
                default: return event.action
                }
            }()
            return (kind, ISO8601DateFormatter().string(from: event.at))
        }
        ReminderOfflineStore.shared.replacePunches(userId: userId, date: day, punches: punches)
    }

    private func dayKey(_ day: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: day)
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
        ClockFlutterSessionStore.persist(
            userId: userId,
            events: todayEvents,
            sessionState: sessionState.rawValue,
            openSessionStart: openSessionStart,
            breakStartedAt: breakStartedAt
        )
    }

    private func restoreLocalSession(userId: String) {
        let payload: LocalClockSession?
        if let data = UserDefaults.standard.data(forKey: sessionKey(userId)),
           let decoded = try? JSONDecoder().decode(LocalClockSession.self, from: data) {
            payload = decoded
        } else if let events = ClockFlutterSessionStore.restoreEvents(userId: userId) {
            payload = LocalClockSession(
                state: ClockTodayHydration.sessionState(from: events).rawValue,
                events: events,
                breakStartedAt: events.last(where: { $0.action == AttendanceAction.breakStart })?.at,
                openSessionStart: events.first(where: { $0.action == AttendanceAction.checkIn })?.at
            )
        } else {
            payload = nil
        }
        guard let payload else {
            clearInMemorySession()
            return
        }
        let now = trustedTime.displayNow()
        let start = payload.openSessionStart
            ?? payload.events.first(where: { $0.action == AttendanceAction.checkIn })?.at
        let closedToday = payload.events.contains {
            $0.action == AttendanceAction.checkOut && Calendar.current.isDate($0.at, inSameDayAs: now)
        }
        let keepOpen = start.map { ClockSessionPolicy.keepsOpenSession(checkIn: $0, now: now) } ?? false
        let pastLimitOpen = start.map {
            payload.state != ClockSessionState.idle.rawValue
                && ClockSessionPolicy.isPastLimit(checkIn: $0, now: now)
        } ?? false

        if keepOpen || pastLimitOpen {
            todayEvents = payload.events
            breakStartedAt = payload.breakStartedAt
            openSessionStart = start
        } else {
            todayEvents = payload.events.filter { Calendar.current.isDate($0.at, inSameDayAs: now) }
            breakStartedAt = payload.breakStartedAt.flatMap {
                Calendar.current.isDate($0, inSameDayAs: now) ? $0 : nil
            }
            openSessionStart = payload.openSessionStart.flatMap {
                Calendar.current.isDate($0, inSameDayAs: now) ? $0 : nil
            }
            if todayEvents.isEmpty || (!closedToday && todayEvents.isEmpty) {
                breakStartedAt = nil
                openSessionStart = nil
            }
        }
        // Stored `onBreak` can be stale after portal overnight punches sort
        // before the check-in. Recompute from the punches Flutter would keep.
        sessionState = todayEvents.isEmpty
            ? .idle
            : ClockTodayHydration.sessionState(from: todayEvents)
        if sessionState == .onBreak {
            breakStartedAt = breakStartedAt
                ?? todayEvents.last(where: { $0.action == AttendanceAction.breakStart })?.at
        } else {
            breakStartedAt = nil
        }
        if sessionState == .idle {
            openSessionStart = nil
        } else if openSessionStart == nil {
            openSessionStart = todayEvents.first(where: { $0.action == AttendanceAction.checkIn })?.at
        }
    }

    /// Flutter `ensureMaxSessionAutoCheckout` — close an open session at 24h.
    private func ensureMaxSessionAutoCheckout() {
        guard sessionState != .idle, let start = openSessionStart else { return }
        let now = trustedTime.displayNow()
        guard ClockSessionPolicy.isPastLimit(checkIn: start, now: now) else { return }
        _ = punchNow(action: AttendanceAction.checkOut, office: nil)
    }
}

private struct LocalClockSession: Codable {
    var state: String
    var events: [ClockEvent]
    var breakStartedAt: Date?
    var openSessionStart: Date?
}
