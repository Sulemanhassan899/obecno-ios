import SwiftUI

/// Flutter `forgot_password.dart`
struct ForgotPasswordScreen: View {
    private struct CheckEmailPayload: Identifiable {
        let id = UUID()
        let email: String
    }

    @Environment(AppEnvironment.self) private var env
    @State private var email: String = ""
    @State private var errorText: String?
    @State private var checkEmailPayload: CheckEmailPayload?
    @State private var suppressAutoFocus = false

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ObecnoBackBar {
                            if !env.router.path.isEmpty {
                                env.router.path.removeLast()
                            }
                        }

                        AppText.h4("Forgot Password")
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)

                        ObecnoTextField(
                            label: "Email",
                            placeholder: "Enter your email",
                            text: $email,
                            keyboard: .emailAddress,
                            errorText: errorText,
                            autoFocus: !suppressAutoFocus
                        )
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 40)
                        .onChange(of: email) { _, _ in errorText = nil }
                    }
                }
                .scrollDismissesKeyboard(.interactively)

                MyButton(
                    title: "Reset Password",
                    backgroundColor: ObecnoColors.black,
                    isEnabled: !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    isLoading: env.auth.isBusy
                ) {
                    Task { await reset() }
                }
                .padding(.top, 8)
                .padding(.bottom, 8)
            }
            .padding(.horizontal, ObecnoPage.horizontal)
            .background(ObecnoColors.background.ignoresSafeArea(.container))

        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $checkEmailPayload) { payload in
            ForgotPasswordSheet(
                email: payload.email,
                onClose: { checkEmailPayload = nil },
                onSignIn: {
                    checkEmailPayload = nil
                    env.router.root = .loginEmail
                    env.router.path = []
                }
            )
            .appSheetPresentation(AppSheetDetents.medium)
        }
        .onAppear {
            if email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let prefill = env.auth.verifiedEmail.isEmpty
                    ? (AppPreferences.shared.savedLoginEmail ?? "")
                    : env.auth.verifiedEmail
                email = prefill
            }
        }
    }

    private func resignKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    private func reset() async {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            errorText = "Email is required"
            return
        }
        let emailRegex = #/^[\w\-.]+@([\w-]+\.)+[\w-]{2,4}$/#
        if trimmed.wholeMatch(of: emailRegex) == nil {
            errorText = "Enter valid email"
            return
        }
        errorText = nil
        if await env.auth.forgotPassword(email: trimmed) != nil {
            suppressAutoFocus = true
            resignKeyboard()
            try? await Task.sleep(nanoseconds: 200_000_000)
            resignKeyboard()
            checkEmailPayload = CheckEmailPayload(email: trimmed)
        } else {
            errorText = env.auth.errorMessage ?? "Something went wrong"
        }
    }
}
