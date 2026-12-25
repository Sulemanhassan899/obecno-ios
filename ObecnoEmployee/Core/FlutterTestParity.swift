import Foundation

// MARK: - Core (Flutter validators / logger / maps / retry / session)

enum PasswordStrength: Equatable {
    case weak, medium, strong
}

enum Validators {
    static func required(_ value: String?, label: String? = nil) -> String? {
        if value == nil || value!.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(label ?? "This field") is required."
        }
        return nil
    }

    static func email(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Email is required."
        }
        let regex = try? NSRegularExpression(pattern: #"^[\w\-.]+@([\w-]+\.)+[\w]{2,4}$"#)
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        if regex?.firstMatch(in: trimmed, range: range) == nil {
            return "Enter a valid email."
        }
        return nil
    }

    static func phone(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Phone is required."
        }
        let digits = value.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        let regex = try? NSRegularExpression(pattern: #"^0[0-9]{10}$"#)
        let range = NSRange(digits.startIndex..., in: digits)
        if regex?.firstMatch(in: digits, range: range) == nil {
            return "Enter a valid Pakistani phone (03XXXXXXXXX)."
        }
        return nil
    }

    static func phoneNumber(_ value: String?, minLength: Int = 9, maxLength: Int = 15) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Phone is required."
        }
        let digits = value.replacingOccurrences(of: #"\D"#, with: "", options: .regularExpression)
        if digits.count < minLength || digits.count > maxLength {
            return "Enter a valid phone number."
        }
        return nil
    }

    static func selection(_ value: String?, label: String = "This field") -> String? {
        if value == nil || value!.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(label) is required."
        }
        return nil
    }

    static func password(_ value: String?, minLength: Int = 8) -> String? {
        guard let value, !value.isEmpty else { return "Password is required." }
        if value.count < minLength { return "Password must be at least \(minLength) characters." }
        if value.range(of: "[a-z]", options: .regularExpression) == nil {
            return "Password must include a lowercase letter."
        }
        if value.range(of: "[A-Z]", options: .regularExpression) == nil {
            return "Password must include an uppercase letter."
        }
        if value.range(of: "[0-9]", options: .regularExpression) == nil {
            return "Password must include a number."
        }
        if value.range(of: #"[!@#$%^&*(),.?":{}|<>_\-+=]"#, options: .regularExpression) == nil {
            return "Password must include a symbol."
        }
        return nil
    }

    static func confirmPassword(_ value: String?, original: String?) -> String? {
        guard let value, !value.isEmpty else { return "Please confirm your password." }
        if value != original { return "Passwords do not match." }
        return nil
    }

    static func passwordStrength(_ value: String?) -> PasswordStrength {
        guard let value, !value.isEmpty else { return .weak }
        var score = 0
        if value.count >= 8 { score += 1 }
        if value.count >= 12 { score += 1 }
        if value.range(of: "[a-z]", options: .regularExpression) != nil { score += 1 }
        if value.range(of: "[A-Z]", options: .regularExpression) != nil { score += 1 }
        if value.range(of: "[0-9]", options: .regularExpression) != nil { score += 1 }
        if value.range(of: #"[!@#$%^&*(),.?":{}|<>_\-+=]"#, options: .regularExpression) != nil { score += 1 }
        if score >= 5 { return .strong }
        if score >= 3 { return .medium }
        return .weak
    }
}

enum AppLogger {
    private static let sensitiveKeys: Set<String> = [
        "password", "current_password", "new_password", "new_password_confirm",
        "access_token", "refresh_token", "token", "authorization",
        "lat", "lon", "latitude", "longitude", "lat_lon", "latlon",
    ]

    static func redact(_ data: Any?) -> Any? {
        guard let data else { return nil }
        if let map = data as? [String: Any] {
            var out: [String: Any] = [:]
            for (key, value) in map {
                let k = key.lowercased()
                if sensitiveKeys.contains(k) || k.contains("password") || k.contains("token") || k == "authorization" {
                    out[key] = "***"
                } else {
                    out[key] = redact(value) as Any
                }
            }
            return out
        }
        if let list = data as? [Any] {
            return list.map { redact($0) as Any }
        }
        if let s = data as? String, s.lowercased().hasPrefix("bearer ") {
            return "Bearer ***"
        }
        return data
    }
}

enum MapsLauncher {
    static func pinUris(lat: Double, lon: Double, label: String? = nil) -> [URL] {
        let query = "\(lat),\(lon)"
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let pinLabel = {
            let t = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return t.isEmpty ? "Location" : t
        }()
        let labeledQuery = "\(query)(\(pinLabel))".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let encodedLabel = pinLabel.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? pinLabel
        var uris: [URL] = []
        if let google = URL(string: "https://www.google.com/maps/search/?api=1&query=\(encoded)") {
            uris.append(google)
        }
        if let geo = URL(string: "geo:0,0?q=\(labeledQuery)") { uris.append(geo) }
        if let maps = URL(string: "maps://?ll=\(query)&q=\(encodedLabel)") { uris.append(maps) }
        if let gmaps = URL(string: "comgooglemaps://?q=\(encoded)&center=\(query)&zoom=16") { uris.append(gmaps) }
        if let apple = URL(string: "https://maps.apple.com/?ll=\(query)&q=\(encodedLabel)") { uris.append(apple) }
        return uris
    }
}

struct GoogleMapsParsedLocation: Equatable {
    var latitude: Double
    var longitude: Double
    var label: String?
    var sourceUrl: String?
}

enum GoogleMapsLinkParser {
    static func parseText(_ raw: String) -> GoogleMapsParsedLocation? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let coords = coordsFrom(text) else { return nil }
        return GoogleMapsParsedLocation(
            latitude: coords.0,
            longitude: coords.1,
            label: placeName(from: text),
            sourceUrl: firstURL(in: text)
        )
    }

    private static func placeName(from text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"/maps/place/([^/@]+)"#) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let nameRange = Range(match.range(at: 1), in: text) else { return nil }
        let raw = String(text[nameRange]).replacingOccurrences(of: "+", with: " ")
        return raw.removingPercentEncoding?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstURL(in text: String) -> String? {
        let pattern = #"https?:\/\/(?:maps\.app\.goo\.gl|goo\.gl\/maps|maps\.google\.[^\s]+|www\.google\.[^\s]*\/maps)[^\s]*"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let urlRange = Range(match.range, in: text) else { return nil }
        return String(text[urlRange])
    }

    private static func coordsFrom(_ text: String) -> (Double, Double)? {
        let patterns = [
            #"@(-?\d+\.?\d*),\s*(-?\d+\.?\d*)"#,
            #"!3d(-?\d+\.?\d*)!4d(-?\d+\.?\d*)"#,
            #"[?&](?:q|query|ll)=(-?\d+\.?\d*),\s*(-?\d+\.?\d*)"#,
            #"/search/(-?\d+\.?\d*),\+?(-?\d+\.?\d*)"#,
            #"geo:(-?\d+\.?\d*),(-?\d+\.?\d*)"#,
            #"destination=(-?\d+\.?\d*),(-?\d+\.?\d*)"#,
            #"^(-?\d+\.?\d*),\s*(-?\d+\.?\d*)$"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            guard let match = regex.firstMatch(in: text, range: range),
                  let latR = Range(match.range(at: 1), in: text),
                  let lonR = Range(match.range(at: 2), in: text),
                  let lat = Double(text[latR]),
                  let lon = Double(text[lonR]),
                  lat >= -90, lat <= 90, lon >= -180, lon <= 180 else { continue }
            return (lat, lon)
        }
        return nil
    }
}

final class ApiCancelToken: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var isCancelled = false
    private(set) var reason: String?
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func cancel(_ reason: String? = nil) {
        lock.lock()
        guard !isCancelled else { lock.unlock(); return }
        isCancelled = true
        self.reason = reason
        let pending = waiters
        waiters.removeAll()
        lock.unlock()
        pending.forEach { $0.resume() }
    }

    func whenCancelled() async {
        await withCheckedContinuation { cont in
            lock.lock()
            if isCancelled {
                lock.unlock()
                cont.resume()
            } else {
                waiters.append(cont)
                lock.unlock()
            }
        }
    }
}

enum ApiResponse {
    static func isHttpOk(success: Bool, statusCode: Int?) -> Bool {
        if !success { return false }
        guard let code = statusCode else { return true }
        return code >= 200 && code < 300
    }
}

enum RetryPolicyError: Error, Equatable {
    case cancelled(String?)
}

struct RetryPolicy {
    var maxRetries: Int
    var retryDelay: TimeInterval

    init(maxRetries: Int = APIConstants.maxRetries, retryDelay: TimeInterval = APIConstants.retryBaseDelay) {
        self.maxRetries = maxRetries
        self.retryDelay = retryDelay
    }

    func run<T>(
        method: String?,
        cancelToken: ApiCancelToken? = nil,
        request: () async throws -> T
    ) async throws -> T {
        var attempt = 0
        while true {
            if cancelToken?.isCancelled == true {
                throw RetryPolicyError.cancelled(cancelToken?.reason)
            }
            do {
                return try await request()
            } catch {
                let verb = (method ?? "GET").uppercased()
                let idempotent = verb == "GET"
                if !idempotent || attempt >= maxRetries { throw error }
                attempt += 1
                if retryDelay > 0 {
                    try await Task.sleep(nanoseconds: UInt64(retryDelay * 1_000_000_000))
                }
            }
        }
    }
}

final class SessionManager: @unchecked Sendable {
    private let lock = NSLock()
    private var isValid = false
    private var inFlight: Task<Bool, Never>?
    private let validateWithBackend: @Sendable () async -> Bool

    init(validateWithBackend: @escaping @Sendable () async -> Bool) {
        self.validateWithBackend = validateWithBackend
    }

    var isSessionValid: Bool {
        lock.lock(); defer { lock.unlock() }
        return isValid
    }

    func markValid() {
        lock.lock(); isValid = true; lock.unlock()
    }

    func markInvalid() {
        lock.lock(); isValid = false; lock.unlock()
    }

    func validateSession() async -> Bool {
        lock.lock()
        if let inFlight {
            lock.unlock()
            return await inFlight.value
        }
        let task = Task<Bool, Never> { [validateWithBackend] in
            let result = await validateWithBackend()
            return result
        }
        inFlight = task
        lock.unlock()
        let result = await task.value
        lock.lock()
        isValid = result
        inFlight = nil
        lock.unlock()
        return result
    }
}

// MARK: - Auth

enum PasswordLoginError {
    static func message(_ raw: String?) -> String {
        let message = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if message.isEmpty { return "Invalid password." }
        let lower = message.lowercased()
        let isPasswordRule =
            lower.contains("character") || lower.contains("digit") || lower.contains("uppercase")
            || lower.contains("lowercase") || lower.contains("symbol") || lower.contains("at least")
            || lower.contains("too short") || lower.contains("too long")
        if isPasswordRule && !lower.contains("email") { return message }
        let aboutEmailOrSession =
            lower.contains("email") || lower.contains("verify")
            || lower.contains("session has expired") || lower.contains("log in again")
            || lower.contains("login again")
        if aboutEmailOrSession { return "Invalid password." }
        return message
    }
}

struct CommunicationOptions: Equatable {
    var showCall: Bool
    var showMessage: Bool
    var showWhatsapp: Bool
    var showEmail: Bool

    static let all = CommunicationOptions(showCall: true, showMessage: true, showWhatsapp: true, showEmail: true)

    static func parse(_ raw: Any?) -> CommunicationOptions {
        let tokens = tokenSet(raw)
        if tokens.isEmpty { return .all }
        var showCall = false, showMessage = false, showWhatsapp = false, showEmail = false
        for token in tokens {
            switch token {
            case "all", "any":
                return .all
            case "email", "mail":
                showEmail = true
            case "phone", "call", "mobile", "cell":
                showCall = true; showMessage = true; showWhatsapp = true
            case "sms", "msg", "message", "text":
                showMessage = true
            case "whatsapp", "wa":
                showWhatsapp = true
            default:
                break
            }
        }
        if !showCall && !showMessage && !showWhatsapp && !showEmail { return .all }
        return CommunicationOptions(
            showCall: showCall, showMessage: showMessage, showWhatsapp: showWhatsapp, showEmail: showEmail
        )
    }

    private static func tokenSet(_ raw: Any?) -> Set<String> {
        var out = Set<String>()
        if let list = raw as? [Any] {
            for item in list { out.formUnion(tokenSet(item)) }
            return out
        }
        guard let raw else { return out }
        var value = "\(raw)".trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.isEmpty || value == "null" { return out }
        value = value.replacingOccurrences(of: "_", with: ",")
            .replacingOccurrences(of: "/", with: ",")
            .replacingOccurrences(of: "|", with: ",")
            .replacingOccurrences(of: "+", with: ",")
            .replacingOccurrences(of: "-", with: ",")
            .replacingOccurrences(of: " and ", with: ",")
        for part in value.split(separator: ",") {
            let token = part.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "")
            if !token.isEmpty { out.insert(token) }
        }
        return out
    }
}

enum AuthLocationList {
    static func normalize(_ locations: [AuthLocation], defaultLocationId: String?) -> [AuthLocation] {
        let active = locations.filter(\.isActive)
        if active.isEmpty { return [] }
        if active.contains(where: \.isDefault) { return active }
        let defaultId = defaultLocationId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !defaultId.isEmpty, active.contains(where: { $0.id == defaultId }) {
            return active.map { loc in
                var copy = loc
                copy.isDefault = loc.id == defaultId
                return copy
            }
        }
        return active
    }
}

enum AuthHomeTargetResolver {
    static func resolve(role: String?, isEmployee: Bool = true) -> AuthHomeTarget {
        let value = (role ?? "").lowercased()
        if value == "6" || value.contains("manager") || value.contains("owner") || value.contains("admin") || !isEmployee {
            return .manager
        }
        return .employee
    }
}

enum PermissionRequestWait {
    static func shouldAbandon(
        requestCompleted: Bool,
        appInForeground: Bool,
        sawSystemUi: Bool,
        foregroundQuiet: TimeInterval
    ) -> Bool {
        if requestCompleted { return false }
        if !appInForeground { return false }
        let limit: TimeInterval = sawSystemUi ? 2 : 4
        return foregroundQuiet > limit
    }
}

enum RememberMeFlag {
    static func isOn(stored: String?) -> Bool {
        stored == "true"
    }
}

// MARK: - Clock / geofence / trusted time helpers

enum OfficeGeofenceMatcher {
    static func bestInside(offices: [AuthLocation], user: GeoPoint) -> AuthLocation? {
        var best: (AuthLocation, Double)?
        for loc in offices {
            guard let officePoint = loc.geoPoint else { continue }
            let result = GeofenceHelper.evaluate(
                current: user,
                office: officePoint,
                radiusMeters: loc.radiusMeters
            )
            guard result.isInside else { continue }
            if let current = best {
                if result.distanceMeters < current.1 { best = (loc, result.distanceMeters) }
            } else {
                best = (loc, result.distanceMeters)
            }
        }
        return best?.0
    }
}

enum LocationAccuracyGate {
    static let maxAcceptableAccuracyMeters: Double = 50
    static func mockMessage() -> String { "Mock location detected" }
    static func accuracyMessage(_ meters: Int) -> String { "Location accuracy too low (\(meters)m)" }
}

final class FakeMonotonicClock: MonotonicClocking {
    var elapsed: TimeInterval
    init(_ elapsed: TimeInterval) { self.elapsed = elapsed }
    func now() -> TimeInterval { elapsed }
    func advance(_ seconds: TimeInterval) { elapsed += seconds }
}

enum AttendanceSessionTimes {
    static func firstCheckIn(events: [ClockEvent]) -> Date? {
        events.filter { $0.action == AttendanceAction.checkIn }.map(\.at).min()
    }

    static func lastCheckOut(events: [ClockEvent]) -> Date? {
        events.filter { $0.action == AttendanceAction.checkOut }.map(\.at).max()
    }

    static func isOpen(events: [ClockEvent]) -> Bool {
        let sorted = events.sorted { $0.at < $1.at }
        switch sorted.last?.action {
        case AttendanceAction.checkIn, AttendanceAction.breakEnd: return true
        case AttendanceAction.breakStart: return true
        default: return false
        }
    }

    static func workedSeconds(events: [ClockEvent], now: Date) -> TimeInterval {
        let sorted = events.sorted { $0.at < $1.at }
        var total: TimeInterval = 0
        var openStart: Date?
        var breakStart: Date?
        var breakSeconds: TimeInterval = 0
        for event in sorted {
            switch event.action {
            case AttendanceAction.checkIn:
                openStart = event.at
            case AttendanceAction.breakStart:
                breakStart = event.at
            case AttendanceAction.breakEnd:
                if let breakStart { breakSeconds += event.at.timeIntervalSince(breakStart) }
                breakStart = nil
            case AttendanceAction.checkOut:
                if let openStart { total += event.at.timeIntervalSince(openStart) }
                openStart = nil
            default:
                break
            }
        }
        if let openStart {
            total += now.timeIntervalSince(openStart)
        }
        if let breakStart {
            breakSeconds += now.timeIntervalSince(breakStart)
        }
        return max(0, total - breakSeconds)
    }

    static func hourTo24(_ hour12: Int, isPM: Bool) -> Int {
        if isPM { return hour12 == 12 ? 12 : hour12 + 12 }
        return hour12 == 12 ? 0 : hour12
    }
}

enum WorkingDaysParser {
    static func parse(_ raw: String) -> Set<String> {
        Set(
            raw.split(separator: ",").map {
                String($0).trimmingCharacters(in: .whitespacesAndNewlines)
            }.filter { !$0.isEmpty }
        )
    }
}

enum ClockEmptyActiveRestore {
    /// Flutter: an explicit empty active list must not revive the day mirror.
    static func events(activeJSON: String?, dayMirror: [ClockEvent]) -> [ClockEvent] {
        if let activeJSON {
            return ClockFlutterSessionStore.decodeFlutterEvents(activeJSON) ?? []
        }
        return dayMirror
    }
}

enum ReminderPunchResolve {
    static func resolve(fromClock: [ClockEvent]?, saved: [ClockEvent]) -> [ClockEvent] {
        if let fromClock { return fromClock }
        return saved
    }
}

enum ReminderHealth {
    static func needsFix(exactAlarmAllowed: Bool?, batteryUnrestricted: Bool?) -> Bool {
        let exact = exactAlarmAllowed ?? true
        let battery = batteryUnrestricted ?? true
        return !exact || !battery
    }

    /// Flutter `ReminderNotificationPlan.idFor` / `typeForId` — 14-day stride per type.
    static func idFor(_ type: ReminderType, dayOffset: Int = 0, base: Int = 7400, stride: Int = 100) -> Int {
        let index = ReminderType.allCases.firstIndex(of: type) ?? 0
        return base + index * stride + dayOffset
    }

    static func typeForId(_ id: Int, base: Int = 7400, stride: Int = 100) -> ReminderType? {
        let offset = id - base
        guard offset >= 0 else { return nil }
        let index = offset / stride
        let types = ReminderType.allCases
        guard index < types.count else { return nil }
        return types[index]
    }
}

// MARK: - Leaves

enum LeaveStatusCanon {
    static func fromRaw(_ raw: String?, assumeApprovedQuery: Bool = false) -> LeaveStatus {
        let value = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
        if value.isEmpty {
            return assumeApprovedQuery ? .approved : .pending
        }
        if value.contains("reject") || value.contains("denied") || value.contains("deny")
            || value.contains("decline") || value.contains("cancel") {
            return .rejected
        }
        if value.contains("pend") || value.contains("request") || value.contains("await")
            || value.contains("submit") || value == "0" || value == "false" || value == "new" {
            return .pending
        }
        if value.contains("approv") || value.contains("accept") || value == "1" || value == "true" {
            return .approved
        }
        return .pending
    }
}

enum FlutterLeaveRequestStatus {
    static func resolve(_ item: [String: Any]) -> LeaveStatus {
        if bool(item["is_rejected"]) || bool(item["rejected"]) || item["rejected_at"] != nil {
            return .rejected
        }
        if bool(item["is_approved"]) || bool(item["approved"]) || item["approved_at"] != nil {
            return .approved
        }
        if bool(item["is_pending"]) || bool(item["pending"]) {
            return .pending
        }
        let raw = item["approval_status"] ?? item["leave_status"] ?? item["status_label"]
            ?? item["status_text"] ?? item["status"] ?? item["state"] ?? item["badge_status"]
        if let parsed = parsePresent(raw) { return parsed }
        if let code = item["status_id"] ?? item["leave_status_id"] ?? item["approval_status_id"] {
            if let parsed = parsePresent(code) { return parsed }
        }
        return .approved
    }

    private static func parsePresent(_ raw: Any?) -> LeaveStatus? {
        guard let raw else { return nil }
        if let b = raw as? Bool { return b ? .approved : .pending }
        if let n = raw as? Int {
            if n == 1 { return .approved }
            if n == 0 { return .pending }
        }
        let value = "\(raw)".trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
        if value.isEmpty || value == "null" { return nil }
        if value.contains("reject") || value.contains("denied") || value.contains("deny")
            || value.contains("decline") || value.contains("cancel") {
            return .rejected
        }
        if value.contains("pend") || value.contains("request") || value.contains("await")
            || value.contains("submit") || value == "0" || value == "false" || value == "new" {
            return .pending
        }
        if value.contains("approv") || value.contains("accept") || value == "1" || value == "true" {
            return .approved
        }
        return nil
    }

    private static func bool(_ raw: Any?) -> Bool {
        if let b = raw as? Bool { return b }
        if let i = raw as? Int { return i == 1 }
        if let s = raw as? String { return s == "1" || s.lowercased() == "true" }
        return false
    }
}

enum LeaveApprovedDates {
    static func approvedDays(from leaves: [LeaveRequest]) -> Set<String> {
        var out = Set<String>()
        for leave in leaves where leave.status == .approved {
            guard let start = AttendanceFormatters.parseISODate(String(leave.startDate.prefix(10))),
                  let end = AttendanceFormatters.parseISODate(String(leave.endDate.prefix(10))) else { continue }
            var day = start
            let cal = Calendar.current
            while day <= end {
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_US_POSIX")
                f.dateFormat = "yyyy-MM-dd"
                out.insert(f.string(from: day))
                guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        return out
    }
}

// MARK: - Alerts / join / tickets / queue helpers

enum AlertChipVisibility {
    static func reminderVisible(type: ReminderType, chip: AlertFilter) -> Bool {
        switch chip {
        case .checkIn: return ReminderAlertRouting.chip(forType: type.storageKey) == .checkIn
        case .checkOut: return ReminderAlertRouting.chip(forType: type.storageKey) == .checkOut
        case .reminder, .all: return true
        case .leaves, .device: return false
        }
    }
}

enum LeaveAlertMonthFilter {
    static func visible(requestedAt: String?, dateFrom: String, month: Date) -> Bool {
        let stamp: Date? = {
            if let requestedAt, !requestedAt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return AttendanceFormatters.parseISODate(String(requestedAt.prefix(10)))
            }
            return AttendanceFormatters.parseISODate(String(dateFrom.prefix(10)))
        }()
        guard let stamp else { return false }
        let cal = Calendar.current
        return cal.component(.year, from: stamp) == cal.component(.year, from: month)
            && cal.component(.month, from: stamp) == cal.component(.month, from: month)
    }
}

enum JoinDeviceAutoApprove {
    static func isAccountApproved(status: String?) -> Bool {
        let s = (status ?? "").lowercased().replacingOccurrences(of: "_", with: "")
        return s == "approved" || s == "autoapproved"
    }
}

enum HelpFeedbackTicket {
    static func payload(userName: String, userEmail: String, content: String) -> [String: String] {
        ["user_name": userName, "user_email": userEmail, "content": content]
    }
}

enum AttendanceQueueGuard {
    static func canInsert(userId: String?) -> Bool {
        guard let userId else { return false }
        return !userId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
