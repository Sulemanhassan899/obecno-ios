import Foundation

enum AppRoute: Hashable {
    case splash
    case onboarding
    case bookDemo
    case demoRequestSent
    case loginEmail
    case loginPassword
    case forgotPassword
    case enablePermissions
    case youveJoined
    case deviceBlocked
    case employeeTabs
    case managerUnsupported
    case terms
    case privacy
}

@MainActor
@Observable
final class AppRouter {
    var path: [AppRoute] = []
    var root: AppRoute = .splash
    var selectedTab = 0
    var pendingAlertsFilter: AlertFilter?
    var pendingAlertsLeaveKey: String?
    /// Per-tab push depth — bottom nav only on root tab screens (Flutter Navigator.push covers nav).
    private(set) var tabBarHideDepthByTab: [Int: Int] = [:]

    var showsEmployeeTabBar: Bool {
        (tabBarHideDepthByTab[selectedTab] ?? 0) == 0
    }

    func adjustTabBarHide(tab: Int, delta: Int) {
        let next = max(0, (tabBarHideDepthByTab[tab] ?? 0) + delta)
        if next == 0 {
            tabBarHideDepthByTab.removeValue(forKey: tab)
        } else {
            tabBarHideDepthByTab[tab] = next
        }
    }

    func goToAlerts(filter: AlertFilter? = nil, leaveKey: String? = nil) {
        pendingAlertsFilter = filter
        pendingAlertsLeaveKey = leaveKey
        selectedTab = 2
        root = .employeeTabs
        path = []
    }

    /// Apply staged filter once Alerts tab / ViewModel is ready.
    func takePendingAlertsFilter() -> (AlertFilter?, String?) {
        let f = pendingAlertsFilter
        let k = pendingAlertsLeaveKey
        pendingAlertsFilter = nil
        pendingAlertsLeaveKey = nil
        return (f, k)
    }

    func routeAfterSplash(isAuthenticated: Bool = false, isManager: Bool = false) {
        let prefs = AppPreferences.shared
        if !prefs.onboardingCompleted {
            root = .onboarding
            path = []
            return
        }
        if !isAuthenticated {
            root = .loginEmail
            path = []
            return
        }
        if isManager {
            root = .managerUnsupported
            path = []
            return
        }
        if !prefs.permissionsSetupCompleted {
            root = .enablePermissions
            path = []
            return
        }
        root = .employeeTabs
        path = []
    }

    func routeAfterLogin() {
        let prefs = AppPreferences.shared
        if PermissionGate.shouldSkipEnableScreen(
            setupDone: prefs.permissionsSetupCompleted,
            location: false,
            notifications: false,
            motion: false
        ) {
            root = .employeeTabs
            path = []
        } else {
            root = .enablePermissions
            path = []
        }
    }

    func routeAfterPermissions() {
        root = .employeeTabs
        path = []
    }

    func resetToLogin() {
        root = .loginEmail
        path = []
        selectedTab = 0
    }
}
