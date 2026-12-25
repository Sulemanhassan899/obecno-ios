import Foundation

enum AppPreferenceKey {
    static let onboardingCompleted = "onboarding_completed"
    static let permissionsSetupCompleted = "permissions_setup_completed"
    static let savedLoginEmail = "saved_login_email"
    static let sessionActive = "session_active"
    static let sessionUserId = "session_user_id"
    static let sessionUserRole = "session_user_role"
    static let selectedLocationId = "session_selected_location_id"
    static let rememberMe = "remember_me"
    static let joinInviteRecords = "join_invite_records_v1"
    static let joinInviteActiveSession = "join_invite_active_session_v1"
    static let attendanceEditRequests = "attendance_edit_requests_v1"
    static let localInviteSession = "auth_local_invite_session_v1"
}

@MainActor
final class AppPreferences {
    static let shared = AppPreferences()
    private let defaults = UserDefaults.standard
    private let flags = SessionFlagStore.shared

    var onboardingCompleted: Bool {
        get { flags.onboardingCompleted }
        set { flags.onboardingCompleted = newValue }
    }

    var permissionsSetupCompleted: Bool {
        get { flags.permissionsSetupCompleted }
        set { flags.permissionsSetupCompleted = newValue }
    }

    var savedLoginEmail: String? {
        get { flags.savedLoginEmail }
        set { flags.savedLoginEmail = newValue }
    }

    var sessionActive: Bool {
        get { flags.sessionActive }
        set { flags.sessionActive = newValue }
    }

    var sessionUserId: String? {
        get { flags.sessionUserId }
        set { flags.sessionUserId = newValue }
    }

    var sessionUserRole: String? {
        get { flags.sessionUserRole }
        set { flags.sessionUserRole = newValue }
    }

    var selectedLocationId: String? {
        get { flags.selectedLocationId }
        set { flags.selectedLocationId = newValue }
    }

    var rememberMe: Bool {
        get { flags.rememberMe }
        set { flags.rememberMe = newValue }
    }

    var localInviteSession: Bool {
        get { flags.localInviteSession }
        set { flags.localInviteSession = newValue }
    }

    func clearSessionFlags() {
        sessionActive = false
        sessionUserId = nil
        sessionUserRole = nil
        selectedLocationId = nil
        localInviteSession = false
        // Keep permissionsSetupCompleted — OS grants persist across logout (HIG).
    }
}
