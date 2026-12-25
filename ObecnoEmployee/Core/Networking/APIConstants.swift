import Foundation

enum APIConstants {
    static let baseURL = URL(string: "https://app.obecno.com")!
    static let apiVersion = "/api/v1"
    static let connectTimeout: TimeInterval = 15
    static let resourceTimeout: TimeInterval = 20
    static let maxRetries = 3
    static let retryBaseDelay: TimeInterval = 0.5
    static let enableApiLogging = false

    enum Endpoints {
        static let login = "/auth/login"
        static let logout = "/auth/logout"
        static let currentUser = "/auth/me"
        static let refresh = "/auth/refresh"
        static let forgot = "/auth/forgot-password"
        static let changePassword = "/auth/change-password"

        static let attendance = "/employee/attendance"
        static let attendanceDetails = "/employee/attendance/details"
        static let attendanceEdit = "/employee/attendance/edit"
        static let attendanceCalendar = "/employee/calendar"

        static let employeeProfile = "/employee/profile"
        static let employeeProfilePhoto = "/employee/profile/photo"
        static let employeeDashboard = "/employee/dashboard"
        static let employeeLeaves = "/employee/leaves"
        static let employeeLeaveBalances = "/employee/leaves/balances"
        static let employeeLeaveTypes = "/employee/leaves/types"
        static let employeeLeaveApply = "/employee/leaves/apply"

        static let companyProfile = "/employee/company-profile"
        static let companyCalendar = "/employee/company-calendar"

        static let termsAndConditions = "/terms-and-conditions"
        static let privacyPolicy = "/privacy-policy"

        static let tickets = "/employee/tickets"
        static let ticketsMeta = "/employee/tickets/meta"

        static let devices = "/employee/devices"
        static let permissions = "/employee/permissions"
    }
}
