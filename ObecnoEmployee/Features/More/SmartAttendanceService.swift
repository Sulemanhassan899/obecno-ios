import Foundation
import UserNotifications

/// Flutter `SmartAttendanceService` — auto check-in + enter/leave notify + 5‑min checkout nag.
@MainActor
@Observable
final class SmartAttendanceService {
    private let locationService: LocationService
    private var samplingTask: Task<Void, Never>?
    private(set) var enabled = false
    private(set) var lastAutoAction: String?

    private var wasInside: Bool?
    private var lastEnterNotifyKey: String?
    private var lastLeaveNotifyKey: String?
    private var lastCheckoutNagAt: Date?
    private var lastCheckoutAt: Date?
    private let checkoutNagInterval: TimeInterval = 5 * 60
    private let recheckInCooldown: TimeInterval = 5 * 60

    /// Optional bridges from AppEnvironment / ReminderSettings.
    var enterNotifyEnabled: () -> Bool = { true }
    var leaveNotifyEnabled: () -> Bool = { true }
    var smartToggleEnabled: () -> Bool = { true }
    var onPremisesNotify: ((Bool, Bool, String) -> Void)?
    var onCheckoutNag: ((String) -> Void)?

    var isEnabledBinding: Bool {
        get { enabled }
        set {
            enabled = newValue
            UserDefaults.standard.set(newValue, forKey: "smart_attendance_enabled")
            if !newValue { stop() }
        }
    }

    init(locationService: LocationService = .shared) {
        self.locationService = locationService
        enabled = UserDefaults.standard.bool(forKey: "smart_attendance_enabled")
    }

    func startSampling(
        office: @escaping () -> AuthLocation?,
        sessionState: @escaping () -> ClockSessionState,
        onAutoCheckIn: @escaping () async -> Void
    ) {
        stop()
        guard enabled || smartToggleEnabled() else { return }
        samplingTask = Task {
            while !Task.isCancelled {
                await evaluate(
                    office: office(),
                    sessionState: sessionState(),
                    onAutoCheckIn: onAutoCheckIn
                )
                try? await Task.sleep(nanoseconds: 45_000_000_000) // Flutter ~45s
            }
        }
    }

    func stop() {
        samplingTask?.cancel()
        samplingTask = nil
    }

    func markCheckedOut() {
        lastCheckoutAt = Date()
    }

    private func evaluate(
        office: AuthLocation?,
        sessionState: ClockSessionState,
        onAutoCheckIn: () async -> Void
    ) async {
        let smartOn = enabled || smartToggleEnabled()
        guard let office, let point = office.geoPoint else { return }
        guard let current = try? await locationService.currentPoint() else { return }

        let result = GeofenceHelper.evaluate(
            current: current,
            office: point,
            radiusMeters: office.radiusMeters
        )
        let isInside = result.isInside
        let becameInside = wasInside == false && isInside
        let becameOutside = wasInside == true && !isInside
        wasInside = isInside

        let locationName = office.name.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "work"
        let checkedIn = sessionState == .checkedIn || sessionState == .onBreak

        var punchedIn = false
        if isInside, smartOn, sessionState == .idle {
            let cooled = lastCheckoutAt.map { Date().timeIntervalSince($0) >= recheckInCooldown } ?? true
            if cooled {
                lastAutoAction = "auto_checkin"
                await onAutoCheckIn()
                punchedIn = true
            }
        }

        let forceNotify = becameInside || becameOutside || punchedIn
        await notifyPresence(
            inside: isInside,
            checkedIn: checkedIn || punchedIn,
            locationName: locationName,
            force: forceNotify
        )

        if !isInside, smartOn {
            await maybeCheckoutNag(
                locationName: locationName,
                checkedIn: checkedIn,
                force: becameOutside
            )
        } else if isInside {
            lastCheckoutNagAt = nil
        }
    }

    private func notifyPresence(
        inside: Bool,
        checkedIn: Bool,
        locationName: String,
        force: Bool
    ) async {
        if inside, !enterNotifyEnabled() { return }
        if !inside, !leaveNotifyEnabled() { return }
        // Smart nag owns repeating "please check out" while outside + checked in.
        if !inside, checkedIn, enabled || smartToggleEnabled() { return }

        let key = "\(inside ? "in" : "out")_\(checkedIn ? "ci" : "co")"
        if inside {
            if !force, lastEnterNotifyKey == key { return }
            lastEnterNotifyKey = key
        } else {
            if !force, lastLeaveNotifyKey == key { return }
            lastLeaveNotifyKey = key
        }

        onPremisesNotify?(inside, checkedIn, locationName)
        await fireLocal(
            title: ReminderCopy.smartAttendanceTitle,
            body: ReminderCopy.premisesBody(inside: inside, checkedIn: checkedIn, locationName: locationName),
            payload: inside ? "smart-enter" : "smart-leave"
        )
    }

    private func maybeCheckoutNag(
        locationName: String,
        checkedIn: Bool,
        force: Bool
    ) async {
        guard enabled || smartToggleEnabled() else { return }
        guard checkedIn else {
            lastCheckoutNagAt = nil
            return
        }
        let now = Date()
        if !force, let last = lastCheckoutNagAt, now.timeIntervalSince(last) < checkoutNagInterval {
            return
        }
        lastCheckoutNagAt = now
        onCheckoutNag?(locationName)
        await fireLocal(
            title: ReminderCopy.smartAttendanceTitle,
            body: ReminderCopy.leavePleaseCheckOut(locationName),
            payload: "smart-checkout-nag"
        )
    }

    private func fireLocal(title: String, body: String, payload: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = [
            "type": ReminderType.smartAttendance.rawValue,
            "title": title,
            "body": body,
            "payload": payload,
        ]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.3, repeats: false)
        let id = "smart_\(payload)_\(Int(Date().timeIntervalSince1970))"
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
        NotificationCenter.default.post(
            name: .obecnoReminderDelivered,
            object: nil,
            userInfo: content.userInfo
        )
    }
}

private extension String {
    var nilIfEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
