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
    private(set) var isLocalInviteSession = false
    let policyCache = CompanyPolicyCache()
    /// Captured before tokens/session flags clear so logout can wipe this employee.
    var onWillLogout: ((String?) async -> Void)?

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
        isLocalInviteSession = prefs.localInviteSession
        if let token = await tokenService.currentToken(), !token.accessToken.isEmpty {
            isAuthenticated = true
            homeTarget = resolveHomeTarget(role: prefs.sessionUserRole)
            if isLocalInviteSession, let uid = prefs.sessionUserId {
                user = AuthUser(
                    id: uid,
                    name: prefs.savedLoginEmail ?? "Employee",
                    email: prefs.savedLoginEmail ?? "",
                    role: prefs.sessionUserRole,
                    roleIds: ["employee"],
                    company: await tokenService.cachedCompany(),
                    locations: await tokenService.cachedLocations(),
                    token: token,
                    permissions: await tokenService.cachedPermissions(),
                    isEmployee: true,
                    department: nil,
                    joiningDate: nil,
                    photoUrl: nil
                )
                return
            }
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
            isLocalInviteSession = false
            prefs.localInviteSession = false
            prefs.rememberMe = rememberMe
            if rememberMe {
                prefs.savedLoginEmail = verifiedEmail
            } else {
                prefs.savedLoginEmail = nil
            }
            return true
        } catch {
            errorMessage = PasswordLoginError.message(error.localizedDescription)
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

    /// Flutter debug `loginWithLocalInvite`. Release always returns false.
    func loginWithLocalInvite(contact: String, companyName: String, locationName: String?) async -> Bool {
        guard DebugLocalInvite.isAllowed else {
            errorMessage = "Invite login is not available. Open your invite link, then sign in with your account password."
            return false
        }
        let trimmed = contact.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Please enter your email again."
            return false
        }
        let local = trimmed.contains("@") ? String(trimmed.split(separator: "@").first ?? "") : trimmed
        let parts = local
            .replacingOccurrences(of: "[^A-Za-z0-9._\\-]+", with: " ", options: .regularExpression)
            .split { $0 == "." || $0 == "_" || $0 == "-" || $0 == " " }
            .map { part -> String in
                let v = part.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let first = v.first else { return v }
                return String(first).uppercased() + v.dropFirst()
            }
            .filter { !$0.isEmpty }
        let name = parts.isEmpty ? "Employee" : parts.joined(separator: " ")
        let locations: [AuthLocation] = {
            guard let locationName, !locationName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return []
            }
            return [
                AuthLocation(
                    id: "local_location",
                    name: locationName.trimmingCharacters(in: .whitespacesAndNewlines),
                    latitude: nil,
                    longitude: nil,
                    radiusMeters: nil,
                    isDefault: true,
                    isActive: true,
                    coordinatesRaw: nil
                )
            ]
        }()
        let localUser = AuthUser(
            id: "local_invite_\(abs(trimmed.hashValue))",
            name: name,
            email: trimmed.contains("@") ? trimmed : "\(trimmed)@invite.local",
            role: "employee",
            roleIds: ["employee"],
            company: AuthCompany(
                id: "local_company",
                name: companyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Your company"
                    : companyName
            ),
            locations: locations,
            token: TokenModel(
                accessToken: "local_invite_token",
                tokenType: "Bearer",
                expiresIn: TokenModel.defaultExpiresInSeconds,
                issuedAt: Date(),
                refreshToken: nil
            ),
            permissions: [],
            isEmployee: true,
            department: nil,
            joiningDate: nil,
            photoUrl: nil
        )
        verifiedEmail = trimmed
        await applyAuthenticatedUser(localUser, resetSelection: true)
        isLocalInviteSession = true
        prefs.localInviteSession = true
        prefs.savedLoginEmail = trimmed
        return true
    }

    func logout(revokeOnServer: Bool = true) async {
        let loggedOutUserId = user?.id ?? prefs.sessionUserId
        if revokeOnServer, !isLocalInviteSession {
            try? await repository.logout()
        }
        await onWillLogout?(loggedOutUserId)
        policyCache.invalidate()
        await tokenService.clearAll()
        prefs.clearSessionFlags()
        user = nil
        isAuthenticated = false
        isLocalInviteSession = false
        sessionEpoch += 1
    }

    func handleUnauthorized() async {
        await logout(revokeOnServer: false)
    }

    /// Flutter 401 recovery: `POST /auth/refresh`. Missing refresh route is a failure, not a crash.
    func refreshSession() async -> Bool {
        guard let current = await tokenService.currentToken(), !current.accessToken.isEmpty else {
            return false
        }
        do {
            var next = try await repository.refresh(
                refreshToken: current.refreshToken,
                accessToken: current.accessToken
            )
            if next.refreshToken == nil || next.refreshToken?.isEmpty == true {
                next.refreshToken = current.refreshToken
            }
            try await tokenService.saveToken(next)
            return true
        } catch {
            return false
        }
    }

    /// Soft resume: refresh, then `/auth/me`. Logout only when the server confirms the session is dead.
    func refreshWorkspace() async {
        guard isAuthenticated else { return }
        _ = await refreshSession()
        do {
            let me = try await repository.currentUser()
            await applyAuthenticatedUser(me, resetSelection: false)
        } catch APIError.unauthorized(_) {
            await logout(revokeOnServer: false)
        } catch {
            // Keep local session on network blips.
        }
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
        try? await tokenService.cachePermissionLocation(user.permissionLocation)
        policyCache.markRefreshed()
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
