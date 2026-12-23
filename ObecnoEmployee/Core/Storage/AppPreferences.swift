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

    var onboardingCompleted: Bool {
        get { defaults.bool(forKey: AppPreferenceKey.onboardingCompleted) }
        set { defaults.set(newValue, forKey: AppPreferenceKey.onboardingCompleted) }
    }

    var permissionsSetupCompleted: Bool {
        get { defaults.bool(forKey: AppPreferenceKey.permissionsSetupCompleted) }
        set { defaults.set(newValue, forKey: AppPreferenceKey.permissionsSetupCompleted) }
    }

    var savedLoginEmail: String? {
        get { defaults.string(forKey: AppPreferenceKey.savedLoginEmail) }
        set { defaults.set(newValue, forKey: AppPreferenceKey.savedLoginEmail) }
    }

    var sessionActive: Bool {
        get { defaults.bool(forKey: AppPreferenceKey.sessionActive) }
        set { defaults.set(newValue, forKey: AppPreferenceKey.sessionActive) }
    }

    var sessionUserId: String? {
        get { defaults.string(forKey: AppPreferenceKey.sessionUserId) }
        set { defaults.set(newValue, forKey: AppPreferenceKey.sessionUserId) }
    }

    var sessionUserRole: String? {
        get { defaults.string(forKey: AppPreferenceKey.sessionUserRole) }
        set { defaults.set(newValue, forKey: AppPreferenceKey.sessionUserRole) }
    }

    var selectedLocationId: String? {
        get { defaults.string(forKey: AppPreferenceKey.selectedLocationId) }
        set { defaults.set(newValue, forKey: AppPreferenceKey.selectedLocationId) }
    }

    var rememberMe: Bool {
        get { defaults.object(forKey: AppPreferenceKey.rememberMe) as? Bool ?? true }
        set { defaults.set(newValue, forKey: AppPreferenceKey.rememberMe) }
    }

    func clearSessionFlags() {
        sessionActive = false
        sessionUserId = nil
        sessionUserRole = nil
        selectedLocationId = nil
        // Keep permissionsSetupCompleted — OS grants persist across logout (HIG).
    }
}
