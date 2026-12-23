import Foundation
import SwiftUI

@MainActor
@Observable
final class AppEnvironment {
    let auth: AuthViewModel
    let router: AppRouter
    let location: LocationService
    let trustedTime: EmployeeTrustedTime
    let sync: SyncService
    let clock: ClockViewModel
    let attendance: AttendanceViewModel
    let leaves: LeavesViewModel
    let alerts: AlertsViewModel
    let devices: DeviceViewModel
    let reminders: ReminderSettingsViewModel
    let join: JoinInviteViewModel
    let smartAttendance: SmartAttendanceService
    let profile: ProfileViewModel

    init() {
        let trusted = EmployeeTrustedTime()
        trusted.initStore()
        let sync = SyncService()
        let auth = AuthViewModel()
        sync.userIdProvider = { AppPreferences.shared.sessionUserId }

        self.auth = auth
        self.router = AppRouter()
        self.location = .shared
        self.trustedTime = trusted
        self.sync = sync
        self.clock = ClockViewModel(sync: sync, trustedTime: trusted)
        self.attendance = AttendanceViewModel()
        self.leaves = LeavesViewModel()
        self.alerts = AlertsViewModel()
        self.devices = DeviceViewModel()
        self.reminders = ReminderSettingsViewModel()
        self.join = JoinInviteViewModel()
        self.smartAttendance = SmartAttendanceService()
        self.profile = ProfileViewModel()

        self.devices.userIdProvider = { AppPreferences.shared.sessionUserId }

        // Flutter: rebuild reminder plan after every punch / break.
        self.clock.onPunchCommitted = { [weak self] in
            guard let self else { return }
            if self.clock.sessionState == .idle {
                self.smartAttendance.markCheckedOut()
            }
            self.reminders.reschedule(
                events: self.clock.todayEvents,
                breakStartedAt: self.clock.breakStartedAt
            )
        }
        self.reminders.reschedule(
            events: self.clock.todayEvents,
            breakStartedAt: self.clock.breakStartedAt
        )

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-schedule_test_notification") {
            Task { await self.reminders.scheduleTestNotification(inSeconds: 3) }
        }
        #endif

        APIClient.shared.onUnauthorized = { [weak auth] in
            await auth?.handleUnauthorized()
        }

        sync.onSyncing = { [weak self] in
            Task { @MainActor in
                self?.clock.showSyncing()
            }
        }
        sync.onSynced = { [weak self] success in
            Task { @MainActor in
                self?.clock.showSynced(success: success)
            }
        }

        let routerRef = self.router
        trusted.onRebootSessionEnded = { [weak auth] message in
            Task { @MainActor in
                await auth?.logout()
                routerRef.resetToLogin()
                _ = message
            }
        }

        self.devices.onApprovalStateChanged = { [weak self] state, name in
            self?.alerts.observeDeviceStatus(state, deviceName: name)
        }

        // Flutter AppGuard + SyncService: flush queues when connectivity returns.
        NetworkMonitor.shared.onConnectivityChanged = { [weak self] online in
            guard online, let self else { return }
            Task { @MainActor in
                await self.sync.syncPendingData()
                if let userId = self.auth.user?.id {
                    await self.leaves.load(userId: userId)
                }
            }
        }
    }

    func bootstrap() async {
        // Critical path: restore session only. Heavy loads run after first paint.
        await auth.bootstrapFromStorage()
        if auth.isAuthenticated, let userId = auth.user?.id {
            trustedTime.ensureLogin(userId: userId, createIfMissing: false)
            wireReminderAlerts()
            // Background warm-up — do not block splash / login first frame.
            Task { @MainActor in
                await devices.refreshAndRegister()
                let deviceName = devices.devices.first(where: \.isCurrent)?.name
                    ?? devices.devices.first?.name
                    ?? "This device"
                alerts.observeDeviceStatus(devices.approvalState, deviceName: deviceName)
                if devices.approvalState == .blocked {
                    router.root = .deviceBlocked
                }
                await leaves.load(userId: userId)
                alerts.syncLeaveAlerts(from: leaves.requests, notify: false)
                startLeaveAlertPolling(userId: userId)
                startSmartAttendanceIfNeeded()
                await profile.load(userId: userId, fallbackUser: auth.user)
                await sync.syncPendingData()
            }
        }
        // Do not route here — Splash owns post-animation navigation via
        // `router.routeAfterSplash(...)` so the logo screen is visible.
    }

    /// Flutter employee leave decision poll (30s / 60s).
    func startLeaveAlertPolling(userId: String) {
        alerts.startLeavePolling { [weak self] in
            guard let self else { return [] }
            await self.leaves.load(userId: userId)
            return self.leaves.requests
        }
    }

    private static var reminderAlertsWired = false

    /// Reminder deliveries → Alerts list + nav badge (Flutter flagUnseenFromReminder).
    func wireReminderAlerts() {
        guard !Self.reminderAlertsWired else { return }
        Self.reminderAlertsWired = true
        NotificationCenter.default.addObserver(
            forName: .obecnoReminderDelivered,
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                guard let self else { return }
                let info = note.userInfo ?? [:]
                let title = (info["title"] as? String) ?? "Reminder"
                let body = (info["body"] as? String) ?? ""
                let type = (info["type"] as? String)
                let id = (info["id"] as? String)
                // Skip leave/device custom banners — those insert their own cards.
                if let payload = info["payload"] as? String,
                   payload.hasPrefix("alert_leave") || payload.hasPrefix("alert_device") {
                    return
                }
                self.alerts.addReminderAlert(
                    title: title,
                    body: body,
                    reminderType: type,
                    id: id.map { "rem_\($0)" }
                )
            }
        }
    }

    func applyInitialRoute() {
        let prefs = AppPreferences.shared
        if !prefs.onboardingCompleted {
            router.root = .onboarding
            return
        }
        if !auth.isAuthenticated {
            router.root = .loginEmail
            return
        }
        if auth.homeTarget == .manager {
            router.root = .managerUnsupported
            return
        }
        if devices.approvalState == .blocked {
            router.root = .deviceBlocked
            return
        }
        if !prefs.permissionsSetupCompleted {
            router.root = .enablePermissions
            return
        }
        if join.showUnverifiedBanner, join.activeCompanyName != nil, router.root == .splash {
            // Prefer employee tabs with banner; you've joined is for fresh invite accept.
        }
        router.root = .employeeTabs
    }

    func startSmartAttendanceIfNeeded() {
        smartAttendance.enterNotifyEnabled = { [weak self] in
            self?.reminders.isEnabled(.enterLocation) ?? false
        }
        smartAttendance.leaveNotifyEnabled = { [weak self] in
            self?.reminders.isEnabled(.leaveLocation) ?? false
        }
        smartAttendance.smartToggleEnabled = { [weak self] in
            self?.reminders.isEnabled(.smartAttendance) ?? false
        }
        // Keep More toggle + reminder smartAttendance flag aligned.
        if reminders.isEnabled(.smartAttendance) {
            smartAttendance.isEnabledBinding = true
        }
        smartAttendance.startSampling(
            office: { [weak self] in self?.auth.selectedLocation },
            sessionState: { [weak self] in self?.clock.sessionState ?? .idle },
            onAutoCheckIn: { [weak self] in
                guard let self else { return }
                self.clock.checkIn(office: self.auth.selectedLocation)
            }
        )
    }

    func handleOpenURL(_ url: URL) {
        join.handleIncomingURL(url)
        if let company = join.activeCompanyName {
            router.root = .youveJoined
            router.path = []
            _ = company
        }
    }
}
