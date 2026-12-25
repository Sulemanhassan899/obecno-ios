import Foundation
import UserNotifications

enum AlertFilter: String, CaseIterable, Identifiable, Codable {
    case all, reminder, leaves, device, checkIn = "check_in", checkOut = "check_out"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "All"
        case .reminder: return "Reminder"
        case .leaves: return "Leaves"
        case .device: return "Device"
        case .checkIn: return "Check-In"
        case .checkOut: return "Check-Out"
        }
    }
}

struct AlertItem: Identifiable, Equatable, Codable {
    var id: String
    var category: AlertFilter
    var title: String
    var body: String
    var createdAt: Date
    /// Flutter leave alert key (`leave_<id>` or `id_status`).
    var leaveKey: String?
    var leaveRequestId: String?
    var leaveStatus: LeaveStatus?
    var deviceName: String?
    var reminderType: String?
    var isRead: Bool
}

/// Flutter `AlertNavigation` — payload parsing + tap routing into Alerts.
enum AlertNavigation {
    static let employeeDevicePayload = "alert_device_employee"
    static let employeeLeavePrefix = "alert_leave_employee"

    private(set) static var pendingOpen = false
    private static var pendingFilter: AlertFilter?
    private static var pendingLeaveKey: String?
    private static var pendingUserInfo: [AnyHashable: Any]?

    static func filter(forPayload payload: String?) -> AlertFilter? {
        guard let payload, !payload.isEmpty else { return nil }
        if isLeavePayload(payload) { return .leaves }
        if payload == "test" || payload == "smart-enabled" { return .reminder }
        if payload.hasPrefix("smart-leave") || payload.hasPrefix("smart-checkout") { return .checkOut }
        if payload.hasPrefix("smart-") { return .checkIn }
        if payload == employeeDevicePayload { return .device }
        if ReminderType.fromStorageKey(payload) != nil
            || ReminderType(rawValue: payload) != nil
            || ["enter_location", "enterLocation", "leave_location", "leaveLocation",
                "smart_attendance", "smartAttendance", "very_long_attendance",
                "veryLongAttendance", "check_in", "check_out", "check_in_missed",
                "check_out_missed", "break_time", "longerBreak", "longer_break"].contains(payload) {
            return ReminderAlertRouting.chip(forType: payload)
        }
        return nil
    }

    static func isLeavePayload(_ payload: String?) -> Bool {
        guard let payload, !payload.isEmpty else { return false }
        return payload == employeeLeavePrefix || payload.hasPrefix("\(employeeLeavePrefix):")
    }

    static func leaveKey(fromPayload payload: String?) -> String? {
        guard isLeavePayload(payload), let payload else { return nil }
        if payload == employeeLeavePrefix { return nil }
        let parts = payload.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        let rest = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        if rest.isEmpty { return nil }
        if Int(rest) != nil { return "leave_\(rest)" }
        return rest.hasPrefix("leave_") ? rest : "leave_\(rest)"
    }

    static func isNavigable(payload: String?) -> Bool {
        guard let payload, !payload.isEmpty else { return false }
        if payload == employeeDevicePayload { return true }
        if isLeavePayload(payload) { return true }
        if payload == "test" || payload.hasPrefix("smart-") { return true }
        if ReminderType.fromStorageKey(payload) != nil || ReminderType(rawValue: payload) != nil {
            return true
        }
        return ReminderAlertRouting.chip(forType: payload) != .reminder
            || ["break_time", "breakTime", "longer_break", "longerBreak"].contains(payload)
    }

    /// Prefer explicit `payload` userInfo; fall back to reminder `type` / leaveKey.
    static func payload(from userInfo: [AnyHashable: Any]?) -> String? {
        if let payload = userInfo?["payload"] as? String, !payload.isEmpty { return payload }
        if let leaveKey = userInfo?["leaveKey"] as? String, !leaveKey.isEmpty {
            return "\(employeeLeavePrefix):\(leaveKey)"
        }
        if let type = userInfo?["type"] as? String, !type.isEmpty {
            if let reminder = ReminderType(rawValue: type) { return reminder.storageKey }
            return type
        }
        if let id = userInfo?["id"] as? String {
            if id.hasPrefix("obecno_rem_") || id.hasPrefix("reminder_") {
                // id ≈ obecno_rem_<storageKey>_<day>_<ts>
                let parts = id.split(separator: "_")
                if parts.count >= 3 {
                    // obecno rem check in ... → reconstruct storage key heuristically
                    return nil
                }
            }
        }
        return nil
    }

    static func handleNotificationTap(userInfo: [AnyHashable: Any]?) {
        let payload = payload(from: userInfo)
        // Reminder notifications always navigate even without explicit payload.
        let typeRaw = userInfo?["type"] as? String
        let navigablePayload = payload
            ?? (typeRaw.flatMap { ReminderType(rawValue: $0)?.storageKey })
            ?? (userInfo?["id"] as? String).flatMap { id -> String? in
                // Device / leave custom ids.
                if id.hasPrefix("alert_leave") { return id }
                if id == "9101" || id.hasPrefix("device_") { return employeeDevicePayload }
                return nil
            }

        if let navigablePayload, !isNavigable(payload: navigablePayload), typeRaw == nil {
            // Still open Alerts on Reminder chip for unknown reminder deliveries.
            if (userInfo?["title"] as? String) != nil {
                pendingOpen = true
                pendingFilter = .reminder
                pendingLeaveKey = nil
                pendingUserInfo = userInfo
                return
            }
            return
        }

        pendingOpen = true
        pendingUserInfo = userInfo
        if let navigablePayload, isLeavePayload(navigablePayload) {
            pendingFilter = .leaves
            pendingLeaveKey = leaveKey(fromPayload: navigablePayload)
        } else if let navigablePayload {
            pendingFilter = filter(forPayload: navigablePayload) ?? .reminder
            pendingLeaveKey = nil
        } else if let typeRaw, let type = ReminderType(rawValue: typeRaw) {
            pendingFilter = filter(forPayload: type.storageKey) ?? .reminder
            pendingLeaveKey = nil
        } else {
            pendingFilter = .reminder
            pendingLeaveKey = nil
        }
    }

    /// Stage cold-start / early tap until splash finishes.
    static func stageColdStart(userInfo: [AnyHashable: Any]?) {
        handleNotificationTap(userInfo: userInfo)
    }

    @MainActor
    static func consumePending(into router: AppRouter) -> Bool {
        guard pendingOpen else { return false }
        pendingOpen = false
        let filter = pendingFilter
        let leaveKey = pendingLeaveKey
        pendingFilter = nil
        pendingLeaveKey = nil
        pendingUserInfo = nil
        router.goToAlerts(filter: filter, leaveKey: leaveKey)
        return true
    }

    @MainActor
    static func applyPendingIfNeeded(router: AppRouter, isReady: Bool) {
        guard isReady, pendingOpen else { return }
        _ = consumePending(into: router)
    }
}

extension ReminderType {
    static func fromStorageKey(_ key: String) -> ReminderType? {
        allCases.first { $0.storageKey == key }
    }
}

/// Flutter `AlertNotificationService` — local banners (default sound).
enum AlertNotificationService {
    private static let employeeDeviceId = "alert_device_employee_9101"
    private static let employeeLeaveIdBase = 9300

    static func notifyEmployeeDeviceApproved(deviceName: String) async {
        let content = UNMutableNotificationContent()
        content.title = "Device request approved"
        content.body = "\(deviceName) is now approved for attendance."
        content.sound = .default
        content.userInfo = [
            "payload": AlertNavigation.employeeDevicePayload,
            "type": "device",
            "id": employeeDeviceId,
        ]
        let request = UNNotificationRequest(
            identifier: employeeDeviceId,
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

    static func notifyEmployeeLeaveDecision(
        approved: Bool,
        leaveType: String,
        leaveId: String?,
        leaveKey: String?
    ) async {
        let type = leaveType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Leave"
            : leaveType.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = leaveKey ?? leaveId.map { "leave_\($0)" } ?? UUID().uuidString
        let numeric = abs(key.hashValue) % 700
        let id = "alert_leave_employee_\(employeeLeaveIdBase + numeric)"
        let content = UNMutableNotificationContent()
        content.title = approved ? "Leave approved" : "Leave rejected"
        content.body = type
        content.sound = .default
        content.userInfo = [
            "payload": "\(AlertNavigation.employeeLeavePrefix):\(key)",
            "leaveKey": key,
            "type": "leaves",
            "id": id,
        ]
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}

@MainActor
@Observable
final class AlertsViewModel {
    private let seenKey = "alerts_seen_ids_v1"
    private let leaveArchiveKey = "alerts_leave_archive_employee_v1"
    private let leaveNotifiedKey = "alerts_leave_notified_employee_v1"
    /// v2: richer `AlertItem` (leaveStatus / reminderType). Migrates from v1 UserDefaults.
    private let itemsKey = "alerts_items_employee_v2"
    private let legacyItemsKey = "alerts_items_employee_v1"
    private let deviceStatusKey = "alerts_device_status_v1"

    private(set) var items: [AlertItem] = []
    private(set) var filter: AlertFilter = .all
    private(set) var tabVisible = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// Flutter `_unseenNotification` — red nav dot until Alerts is viewed.
    private(set) var hasUnseenNotification = false
    private var hasLeaveSyncedOnce = false
    private var leavePollTask: Task<Void, Never>?
    private var focusLeaveKey: String?

    var month: Date = Calendar.current.date(
        from: Calendar.current.dateComponents([.year, .month], from: Date())
    ) ?? Date()

    var showNavBadge: Bool {
        // Flutter: unseen OR (would be pending leaves for manager). Employee: unread/unseen.
        (!tabVisible && hasUnseenNotification) || (!tabVisible && items.contains(where: { !$0.isRead }))
    }

    var filtered: [AlertItem] {
        let inMonth = items.filter { item in
            let c = Calendar.current
            return c.component(.year, from: item.createdAt) == c.component(.year, from: month)
                && c.component(.month, from: item.createdAt) == c.component(.month, from: month)
        }
        if filter == .all { return inMonth }
        return inMonth.filter { $0.category == filter }
    }

    var highlightedLeaveKey: String? { focusLeaveKey }

    init() {
        loadPersistedItems()
    }

    func resetForLogout() {
        stopLeavePolling()
        items = []
        filter = .all
        tabVisible = false
        hasUnseenNotification = false
        hasLeaveSyncedOnce = false
        focusLeaveKey = nil
        errorMessage = nil
        isLoading = false
        for key in [
            EmployeeSessionCleanup.alertsItemsKey,
            EmployeeSessionCleanup.alertsLegacyItemsKey,
            EmployeeSessionCleanup.alertsSeenKey,
            EmployeeSessionCleanup.alertsLeaveArchiveKey,
            EmployeeSessionCleanup.alertsLeaveNotifiedKey,
            EmployeeSessionCleanup.alertsDeviceStatusKey,
        ] {
            UserDefaults.standard.removeObject(forKey: key)
            KeychainStore.remove(key)
        }
    }

    func setTabVisible(_ visible: Bool) {
        tabVisible = visible
        if visible {
            markAlertsSeen()
            focusLeaveKey = nil
        }
    }

    func applyFilter(_ filter: AlertFilter?, leaveKey: String? = nil) {
        self.filter = filter ?? .all
        if let leaveKey {
            focusLeaveKey = leaveKey
            if let idx = items.firstIndex(where: {
                $0.leaveKey == leaveKey
                    || $0.leaveRequestId == leaveKey
                    || $0.leaveKey == "leave_\(leaveKey)"
                    || $0.id == leaveKey
            }) {
                items[idx].isRead = true
                persistItems()
            }
        }
    }

    func flagUnseenFromReminder() {
        guard !tabVisible else { return }
        guard !hasUnseenNotification else { return }
        hasUnseenNotification = true
    }

    // MARK: - Leave decisions (Flutter syncEmployeeLeaveAlerts)

    /// Sync leave approve/reject into Alerts. First pass seeds cards without banners
    /// (Flutter `_hasLeaveSyncedOnce`); later passes notify once per decision.
    func syncLeaveAlerts(from leaves: [LeaveRequest], notify: Bool = true) {
        var archive = loadStringSet(key: leaveArchiveKey)
        var notified = loadStringSet(key: leaveNotifiedKey)
        var didInsert = false
        let seedOnly = !hasLeaveSyncedOnce

        for leave in leaves where leave.status == .approved || leave.status == .rejected {
            let archiveKey = "\(leave.id)_\(leave.status.rawValue)"
            let alertKey = "leave_\(leave.id)"
            let notifyKey = "\(alertKey):\(leave.status == .rejected ? "rejected" : "approved")"
            archive.insert(archiveKey)

            let alreadyHave = items.contains {
                $0.id == archiveKey
                    || ($0.leaveKey == alertKey && $0.leaveStatus == leave.status)
            }
            if alreadyHave {
                notified.insert(notifyKey)
                continue
            }

            let approved = leave.status == .approved
            let item = AlertItem(
                id: archiveKey,
                category: .leaves,
                title: "You have requested a leave",
                body: "\(leave.typeName) · \(leave.startDate) → \(leave.endDate)",
                createdAt: Self.leaveAlertStamp(leave),
                leaveKey: alertKey,
                leaveRequestId: leave.id,
                leaveStatus: leave.status,
                deviceName: nil,
                reminderType: nil,
                isRead: seedOnly || tabVisible
            )
            items.insert(item, at: 0)
            didInsert = true

            if seedOnly {
                notified.insert(notifyKey)
                continue
            }

            if notify, !notified.contains(notifyKey) {
                notified.insert(notifyKey)
                flagUnseenFromReminder()
                Task {
                    await AlertNotificationService.notifyEmployeeLeaveDecision(
                        approved: approved,
                        leaveType: leave.typeName,
                        leaveId: leave.id,
                        leaveKey: alertKey
                    )
                }
            } else {
                notified.insert(notifyKey)
            }
        }

        hasLeaveSyncedOnce = true
        saveStringSet(archive, key: leaveArchiveKey)
        saveStringSet(notified, key: leaveNotifiedKey)
        if didInsert { persistItems() }
    }

    /// Poll leaves while authenticated (30s visible / 60s background).
    func startLeavePolling(load: @escaping () async -> [LeaveRequest]) {
        leavePollTask?.cancel()
        leavePollTask = Task { [weak self] in
            while !Task.isCancelled {
                let interval: UInt64 = (self?.tabVisible == true) ? 30_000_000_000 : 60_000_000_000
                try? await Task.sleep(nanoseconds: interval)
                guard !Task.isCancelled else { break }
                let leaves = await load()
                await MainActor.run {
                    self?.syncLeaveAlerts(from: leaves, notify: true)
                }
            }
        }
    }

    func stopLeavePolling() {
        leavePollTask?.cancel()
        leavePollTask = nil
    }

    // MARK: - Device

    func observeDeviceStatus(_ state: DeviceApprovalState, deviceName: String) {
        let previous = KeychainStore.get(deviceStatusKey) ?? UserDefaults.standard.string(forKey: deviceStatusKey)
        let current: String
        switch state {
        case .approved: current = "approved"
        case .pending: current = "pending"
        case .blocked: current = "blocked"
        case .unregistered: current = "unregistered"
        case .unknown: current = "unknown"
        }
        try? KeychainStore.set(current, forKey: deviceStatusKey)
        UserDefaults.standard.set(current, forKey: deviceStatusKey)

        // First observation — seed only (avoid false "approved" on cold start).
        guard let previous, previous != current else { return }

        // Transition → approved (Flutter employee notice).
        if (previous == "pending" || previous == "unregistered"),
           current == "approved" {
            addDeviceAlert(
                title: "Device request approved",
                body: "\(deviceName) is now approved for attendance.",
                deviceName: deviceName
            )
            Task { await AlertNotificationService.notifyEmployeeDeviceApproved(deviceName: deviceName) }
        }
    }

    func addDeviceAlert(title: String, body: String, deviceName: String? = nil) {
        let id = "device_\(UUID().uuidString)"
        items.insert(
            AlertItem(
                id: id,
                category: .device,
                title: title,
                body: body,
                createdAt: Date(),
                leaveKey: nil,
                leaveRequestId: nil,
                leaveStatus: nil,
                deviceName: deviceName,
                reminderType: nil,
                isRead: tabVisible
            ),
            at: 0
        )
        if !tabVisible { flagUnseenFromReminder() }
        persistItems()
    }

    // MARK: - Reminders

    func addReminderAlert(
        title: String,
        body: String,
        reminderType: String? = nil,
        id: String? = nil
    ) {
        let typeKey = reminderType ?? ""
        let category = ReminderAlertRouting.chip(forType: typeKey)

        let alertId = id ?? UUID().uuidString
        if items.contains(where: { $0.id == alertId }) { return }

        items.insert(
            AlertItem(
                id: alertId,
                category: category,
                title: title,
                body: body,
                createdAt: Date(),
                leaveKey: nil,
                leaveRequestId: nil,
                leaveStatus: nil,
                deviceName: nil,
                reminderType: reminderType,
                isRead: tabVisible
            ),
            at: 0
        )
        if !tabVisible { flagUnseenFromReminder() }
        persistItems()
    }

    // MARK: - Persistence (Keychain + UserDefaults mirror)

    private func markAlertsSeen() {
        hasUnseenNotification = false
        var seen = loadStringSet(key: seenKey)
        for idx in items.indices {
            items[idx].isRead = true
            seen.insert(items[idx].id)
        }
        saveStringSet(seen, key: seenKey)
        persistItems()
    }

    private func loadPersistedItems() {
        if let decoded: [AlertItem] = KeychainStore.getJSON([AlertItem].self, forKey: itemsKey) {
            items = decoded
            stripTemporaryDemoAlertsIfNeeded()
            return
        }
        if let data = UserDefaults.standard.data(forKey: itemsKey),
           let decoded = try? JSONDecoder().decode([AlertItem].self, from: data) {
            items = decoded
            try? KeychainStore.setJSON(decoded, forKey: itemsKey)
            stripTemporaryDemoAlertsIfNeeded()
            return
        }
        // One-time migrate legacy v1 blob (UserDefaults mirror).
        if let data = UserDefaults.standard.data(forKey: legacyItemsKey),
           let decoded = try? JSONDecoder().decode([AlertItem].self, from: data) {
            items = decoded
            stripTemporaryDemoAlertsIfNeeded()
            persistItems()
            return
        }
        if let archive = UserDefaults.standard.stringArray(forKey: leaveArchiveKey) {
            saveStringSet(Set(archive), key: leaveArchiveKey)
        }
        if let seen = UserDefaults.standard.stringArray(forKey: seenKey) {
            saveStringSet(Set(seen), key: seenKey)
        }
    }

    /// Drop leftover TEMP `[DEMO]` / `demo_*` cards from earlier QA seeding.
    private func stripTemporaryDemoAlertsIfNeeded() {
        let before = items.count
        items.removeAll {
            $0.id.hasPrefix("demo_")
                || $0.title.contains("[DEMO]")
                || $0.body.contains("[DEMO]")
                || ($0.leaveKey?.hasPrefix("leave_demo_") == true)
        }
        if items.count != before {
            persistItems()
        }
    }

    /// Flutter `alertSortTime`: request time, else leave start.
    private static func leaveAlertStamp(_ leave: LeaveRequest) -> Date {
        if let raw = leave.createdAt, let parsed = AttendanceFormatters.parseISODate(String(raw.prefix(10))) {
            return parsed
        }
        if let parsed = AttendanceFormatters.parseISODate(String(leave.startDate.prefix(10))) {
            return parsed
        }
        return Date()
    }

    private func persistItems() {
        try? KeychainStore.setJSON(items, forKey: itemsKey)
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: itemsKey)
        }
    }

    private func loadStringSet(key: String) -> Set<String> {
        if let arr: [String] = KeychainStore.getJSON([String].self, forKey: key) {
            return Set(arr)
        }
        if let arr = UserDefaults.standard.stringArray(forKey: key) {
            return Set(arr)
        }
        return []
    }

    private func saveStringSet(_ set: Set<String>, key: String) {
        let arr = Array(set)
        try? KeychainStore.setJSON(arr, forKey: key)
        UserDefaults.standard.set(arr, forKey: key)
    }
}
