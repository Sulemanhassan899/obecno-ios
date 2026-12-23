import Foundation

@MainActor
@Observable
final class AuthViewModel {
    private let repository: AuthRepository
    private let tokenService: TokenService
    private let prefs: AppPreferences

    private(set) var user: AuthUser?
    private(set) var isAuthenticated = false
    private(set) var homeTarget: AuthHomeTarget = .employee
    private(set) var isBusy = false
    private(set) var errorMessage: String?
    private(set) var sessionEpoch = 0

    var verifiedEmail: String = ""

    init(
        repository: AuthRepository = AuthRepository(client: .shared),
        tokenService: TokenService = .shared,
        prefs: AppPreferences = .shared
    ) {
        self.repository = repository
        self.tokenService = tokenService
        self.prefs = prefs
    }

    func bootstrapFromStorage() async {
        guard prefs.sessionActive else {
            isAuthenticated = false
            return
        }
        if let token = await tokenService.currentToken(), !token.accessToken.isEmpty {
            isAuthenticated = true
            homeTarget = resolveHomeTarget(role: prefs.sessionUserRole)
            do {
                let me = try await repository.currentUser()
                await applyAuthenticatedUser(me, resetSelection: false)
            } catch {
                // Keep local session; splash can still route employee home offline.
                if let uid = prefs.sessionUserId {
                    user = AuthUser(
                        id: uid,
                        name: prefs.savedLoginEmail ?? "Employee",
                        email: prefs.savedLoginEmail ?? "",
                        role: prefs.sessionUserRole,
                        roleIds: [],
                        company: await tokenService.cachedCompany(),
                        locations: await tokenService.cachedLocations(),
                        token: token,
                        permissions: await tokenService.cachedPermissions(),
                        isEmployee: homeTarget == .employee,
                        department: nil,
                        joiningDate: nil,
                        photoUrl: nil
                    )
                }
            }
        } else {
            isAuthenticated = false
        }
    }

    func checkEmail(_ email: String) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let exists = try await repository.checkEmail(email.trimmingCharacters(in: .whitespacesAndNewlines))
            if exists {
                verifiedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                errorMessage = "No account found for this email."
            }
            return exists
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func login(password: String, rememberMe: Bool) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let loggedIn = try await repository.login(
                email: verifiedEmail,
                password: password,
                rememberMe: rememberMe
            )
            if loggedIn.isManagerRole && !loggedIn.isEmployee {
                // Employee iOS app: managers are not supported.
                errorMessage = "This app is for employees only. Please use the manager app."
                await logout()
                return false
            }
            await applyAuthenticatedUser(loggedIn, resetSelection: true)
            prefs.rememberMe = rememberMe
            if rememberMe {
                prefs.savedLoginEmail = verifiedEmail
            } else {
                prefs.savedLoginEmail = nil
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func forgotPassword(email: String) async -> String? {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            return try await repository.forgotPassword(email: email)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func logout() async {
        await tokenService.clearAll()
        prefs.clearSessionFlags()
        user = nil
        isAuthenticated = false
        sessionEpoch += 1
    }

    func handleUnauthorized() async {
        await logout()
    }

    private func applyAuthenticatedUser(_ user: AuthUser, resetSelection: Bool) async {
        self.user = user
        isAuthenticated = true
        homeTarget = user.isManagerRole ? .manager : .employee
        prefs.sessionActive = true
        prefs.sessionUserId = user.id
        prefs.sessionUserRole = user.role
        if let token = user.token {
            try? await tokenService.saveToken(token)
        }
        try? await tokenService.cacheCompany(user.company)
        try? await tokenService.cacheLocations(user.locations)
        try? await tokenService.cachePermissions(user.permissions)
        if let radiusItem = user.permissions.first(where: { $0.key == "location_radius" }),
           let meters = Int(radiusItem.value ?? "") {
            UserDefaults.standard.set(meters, forKey: "policy_location_radius_meters")
        }

        if resetSelection || prefs.selectedLocationId == nil {
            let defaultLocation = user.locations.first(where: \.isDefault) ?? user.locations.first
            prefs.selectedLocationId = defaultLocation?.id
        }
    }

    private func resolveHomeTarget(role: String?) -> AuthHomeTarget {
        let value = (role ?? "").lowercased()
        if value.contains("manager") || value.contains("owner") || value.contains("admin") {
            return .manager
        }
        return .employee
    }

    var selectedLocation: AuthLocation? {
        guard let id = prefs.selectedLocationId else {
            return user?.locations.first
        }
        return user?.locations.first(where: { $0.id == id }) ?? user?.locations.first
    }
}
