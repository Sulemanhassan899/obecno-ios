import SwiftUI

/// Flutter `login_pass.dart`
struct LoginPasswordScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var password = ""
    @State private var localError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ObecnoBackBar {
                        if !env.router.path.isEmpty {
                            env.router.path.removeLast()
                        } else {
                            env.router.root = .loginEmail
                        }
                    }

                    AppText.h4("Sign in to your account")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)

                    AppText.h6(env.auth.verifiedEmail)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    ObecnoTextField(
                        label: "Password",
                        placeholder: "Enter your password",
                        text: $password,
                        isSecure: true,
                        showSecureToggle: true,
                        errorText: localError ?? env.auth.errorMessage,
                        autoFocus: true
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 40)
                    .onChange(of: password) { _, _ in
                        localError = nil
                    }

                    Button("Forgot your Password?") {
                        env.router.path.append(.forgotPassword)
                    }
                    .font(ObecnoFont.poppins(14))
                    .foregroundStyle(ObecnoColors.blue)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                }
            }
            .scrollDismissesKeyboard(.interactively)

            MyButton(
                title: "Continue",
                backgroundColor: ObecnoColors.black,
                isEnabled: !password.isEmpty,
                isLoading: env.auth.isBusy
            ) {
                Task { await signIn() }
            }
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
        .padding(.horizontal, ObecnoPage.horizontal)
        .background(ObecnoColors.background.ignoresSafeArea(.container))
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func signIn() async {
        if password.trimmingCharacters(in: .whitespaces).isEmpty {
            localError = "Password is required"
            return
        }
        if password.count < 6 {
            localError = "Minimum 6 characters required"
            return
        }
        if DebugLocalInvite.isAllowed,
           let invite = DebugLocalInvite.match(
            records: env.join.records,
            contact: env.auth.verifiedEmail,
            password: password
           ) {
            if await env.auth.loginWithLocalInvite(
                contact: env.auth.verifiedEmail,
                companyName: invite.companyName,
                locationName: nil
            ) {
                if let userId = env.auth.user?.id {
                    env.trustedTime.ensureLogin(userId: userId, createIfMissing: true)
                    env.reminders.bind(userId: userId)
                }
                await env.routeAfterLoginPreparingPermissions()
            } else {
                localError = env.auth.errorMessage
            }
            return
        }
        if await env.auth.login(password: password, rememberMe: true) {
            if let userId = env.auth.user?.id {
                env.trustedTime.ensureLogin(userId: userId, createIfMissing: true)
                env.reminders.bind(userId: userId)
            }
            if let radius = env.auth.user?.permissions
                .first(where: { $0.key == "location_radius" })
                .flatMap({ Int($0.value ?? "") }) {
                env.clock.applyPolicyRadius(radius)
            }
            await env.routeAfterLoginPreparingPermissions()
        }
    }
}
