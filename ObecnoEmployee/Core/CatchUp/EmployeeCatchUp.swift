import CoreMotion
import Foundation
import UserNotifications

/// Flutter `reminderVisibleOnAlertChip` — enter/smart on Check-In, leave/long on Check-Out.
enum ReminderAlertRouting {
    static func chip(forType raw: String) -> AlertFilter {
        let key = normalize(raw)
        switch key {
        case "check_in", "checkin", "check_in_missed", "checkinmissed",
             "enter_location", "enterlocation",
             "smart_attendance", "smartattendance":
            return .checkIn
        case "check_out", "checkout", "check_out_missed", "checkoutmissed",
             "leave_location", "leavelocation",
             "very_long_attendance", "verylongattendance":
            return .checkOut
        default:
            return .reminder
        }
    }

    static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
    }
}

/// Flutter `holidaysCalendarSwipeMonthDelta`.
enum HolidaysCalendarSwipe {
    static func monthDelta(primaryVelocity: Double) -> Int {
        let threshold = 200.0
        if primaryVelocity <= -threshold { return 1 }
        if primaryVelocity >= threshold { return -1 }
        return 0
    }
}

/// Flutter `ClockController.maxOpenSessionDuration` — overnight open until 24h.
enum ClockSessionPolicy {
    static let maxOpenSessionDuration: TimeInterval = 24 * 60 * 60

    static func keepsOpenSession(checkIn: Date, now: Date) -> Bool {
        let age = now.timeIntervalSince(checkIn)
        return !age.isLess(than: 0) && age < maxOpenSessionDuration
    }

    static func isPastLimit(checkIn: Date, now: Date) -> Bool {
        let age = now.timeIntervalSince(checkIn)
        return !age.isLess(than: 0) && age >= maxOpenSessionDuration
    }
}

/// Flutter `LeaveRequest.fromJson` note aliases + `_retainSubmittedLeave`.
enum LeaveNoteParse {
    static let aliasKeys = [
        "note", "employee_note", "leave_note", "application_note",
        "leave_reason", "employee_reason", "reason", "remarks",
        "comment", "description", "message",
    ]

    static func firstNonEmpty(from json: [String: Any]) -> String? {
        for key in aliasKeys {
            guard let raw = json[key] else { continue }
            let text = "\(raw)".trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, text != "null" { return text }
        }
        return nil
    }

    static func retainSubmitted(
        _ request: LeaveRequest,
        note: String,
        documentName: String?
    ) -> LeaveRequest {
        var next = request
        if (next.reason ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            next.reason = note.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let doc = (documentName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !doc.isEmpty,
           (next.documentName ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            next.documentName = doc
        }
        return next
    }
}

/// Flutter `PUT /employee/leaves/{id}`.
enum LeaveUpdateAPI {
    static let method = "PUT"
    static func path(for leaveId: String) -> String {
        "/employee/leaves/\(leaveId)"
    }
}

/// Flutter first-login gate: When-In-Use + notifications + motion.
enum PermissionGate {
    static func firstLoginReady(location: Bool, notifications: Bool, motion: Bool) -> Bool {
        location && notifications && motion
    }

    static func shouldSkipEnableScreen(
        setupDone: Bool,
        location: Bool,
        notifications: Bool,
        motion: Bool
    ) -> Bool {
        setupDone || firstLoginReady(location: location, notifications: notifications, motion: motion)
    }

    static func notificationsGranted(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional, .ephemeral:
            return true
        default:
            return false
        }
    }

    @MainActor
    static func osFirstLoginReady() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return firstLoginReady(
            location: LocationService.shared.hasWhenInUse,
            notifications: notificationsGranted(settings.authorizationStatus),
            motion: MotionPermission.isGranted
        )
    }
}

/// Flutter splash `Duration(seconds: 4)` resolve + `Duration(seconds: 5)` fail-safe.
enum SplashTimeouts {
    static let resolveSeconds: TimeInterval = 4
    static let failSafeSeconds: TimeInterval = 5

    static func fallbackRoute(isAuthenticated: Bool, onboardingCompleted: Bool) -> AppRoute {
        if isAuthenticated { return .employeeTabs }
        if onboardingCompleted { return .loginEmail }
        return .onboarding
    }
}

enum ClockPollIntervals {
    static let permissionSeconds: TimeInterval = 8
    static let statusSyncSeconds: TimeInterval = 30
    static let devicePollSeconds: TimeInterval = 10
}

/// Flutter `_toastShown` unregistered alert: login / cold start only.
enum UnregisteredDeviceAlert {
    static let message = "you logged in from unregistered device"

    static func shouldToast(source: String, state: DeviceApprovalState) -> Bool {
        guard source == "APP_START" || source == "LOGIN" else { return false }
        return state == .unregistered || state == .pending
    }
}

/// Flutter `clockSkewThreshold` = 2 minutes. Wall vs monotonic elapsed.
enum ClockChangeDetect {
    static let threshold: TimeInterval = 120

    static func changed(wallElapsed: TimeInterval, monoElapsed: TimeInterval) -> Bool {
        abs(wallElapsed - monoElapsed) > threshold
    }

    #if DEBUG
    private static let selfCheck: Bool = {
        assert(!changed(wallElapsed: 120, monoElapsed: 0))
        assert(changed(wallElapsed: 121, monoElapsed: 0))
        return true
    }()
    #endif
}

/// Flutter debug/profile local-invite login. Release always uses the API.
enum DebugLocalInvite {
    static var isAllowed: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    static func match(
        records: [JoinInviteRecord],
        contact: String,
        password: String
    ) -> JoinInviteRecord? {
        let c = contact.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let p = password.trimmingCharacters(in: .whitespacesAndNewlines)
        if p.isEmpty { return nil }
        return records.first { record in
            let stored = (record.password ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !stored.isEmpty, stored == p else { return false }
            return (record.contact ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == c
        }
    }
}

/// Logout wipe for unscoped employee stores. Reminder settings stay (Flutter).
enum EmployeeSessionCleanup {
    static let alertsItemsKey = "alerts_items_employee_v2"
    static let alertsLegacyItemsKey = "alerts_items_employee_v1"
    static let alertsSeenKey = "alerts_seen_ids_v1"
    static let alertsLeaveArchiveKey = "alerts_leave_archive_employee_v1"
    static let alertsLeaveNotifiedKey = "alerts_leave_notified_employee_v1"
    static let alertsDeviceStatusKey = "alerts_device_status_v1"
    static let reminderLogsKey = "reminder_logs_v1"

    static func wipeUnscopedKeys() {
        let defaults = UserDefaults.standard
        for key in [
            alertsItemsKey, alertsLegacyItemsKey, alertsSeenKey,
            alertsLeaveArchiveKey, alertsLeaveNotifiedKey, alertsDeviceStatusKey,
            reminderLogsKey, AppPreferenceKey.attendanceEditRequests,
        ] {
            defaults.removeObject(forKey: key)
            KeychainStore.remove(key)
        }
    }

    static func wipePersistence(userId: String?) {
        wipeUnscopedKeys()
        AttendanceQueueStore.shared.clearAll()
        AttendanceHistoryStore.shared.clearAll()
        ReminderOfflineStore.shared.clearRuntimeKeepingSettings()
        LegalCacheStore.clearAll()
        if let userId, !userId.isEmpty {
            ProfileCacheService.clear(userId: userId)
            DeviceOfflineCache.clear(userId: userId)
        }
    }
}

enum AttendanceDayDestination: Equatable {
    case holiday
    case details
    case leaveDetail
    case overview
}

/// Flutter attendance day tap routing.
enum AttendanceDayRouting {
    static func destination(
        classification: DayClassification,
        hasPunches: Bool,
        hasPendingAdd: Bool,
        decidedLeave: Bool
    ) -> AttendanceDayDestination {
        if decidedLeave { return .leaveDetail }
        if hasPendingAdd { return .details }
        if (classification == .holiday || classification == .weekend) && !hasPunches {
            return .holiday
        }
        if !hasPunches && (classification == .absent || classification == .leave || classification == .unknown) {
            return .overview
        }
        return .details
    }
}

/// Ignore legal deep links so `obecno://terms` is not treated as an invite token.
enum JoinDeepLink {
    static func isDownloadURL(_ url: URL) -> Bool {
        let scheme = (url.scheme ?? "").lowercased()
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased()
        return (scheme == "http" || scheme == "https")
            && (host == "obecno.com" || host == "www.obecno.com")
            && path.hasPrefix("/download")
    }

    static func isJoinURL(_ url: URL) -> Bool {
        if isDownloadURL(url) { return true }
        guard (url.scheme ?? "").lowercased() == "obecno" else { return false }
        let host = (url.host ?? "").lowercased()
        if host == "terms" || host == "privacy" { return false }
        if host == "join" { return true }
        let path = url.path.lowercased()
        if path.contains("join") { return true }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.contains { $0.name == "token" || $0.name == "invite" }
    }

    static func routeAfterDownload(isAuthenticated: Bool) -> AppRoute {
        isAuthenticated ? .employeeTabs : .loginEmail
    }
}

/// Core Motion grant. Restricted (simulator / no coprocessor) matches Flutter `isAllowed`.
enum MotionPermission {
    static var isGranted: Bool {
        guard CMMotionActivityManager.isActivityAvailable() else { return true }
        switch CMMotionActivityManager.authorizationStatus() {
        case .authorized, .restricted:
            return true
        case .notDetermined, .denied:
            return false
        @unknown default:
            return false
        }
    }

    static func request() async -> Bool {
        if isGranted { return true }
        guard CMMotionActivityManager.isActivityAvailable() else { return true }
        return await withCheckedContinuation { continuation in
            let manager = CMMotionActivityManager()
            manager.queryActivityStarting(from: Date(), to: Date(), to: .main) { _, _ in
                manager.stopActivityUpdates()
                continuation.resume(returning: isGranted || CMMotionActivityManager.authorizationStatus() == .restricted)
            }
        }
    }
}
