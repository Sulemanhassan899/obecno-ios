import SwiftUI

/// Flutter `login_email.dart`
struct LoginEmailScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var email = AppPreferences.shared.savedLoginEmail ?? ""
    @State private var errorText: String?
    @State private var isEdited = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ObecnoBackBar {
                        AppPreferences.shared.onboardingCompleted = false
                        env.router.root = .onboarding
                        env.router.path = []
                    }

                    AppText.h4("Enter account details")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)

                    ObecnoTextField(
                        label: "Email",
                        placeholder: "Enter Email Address",
                        text: $email,
                        keyboard: .emailAddress,
                        errorText: errorText,
                        autoFocus: true
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 40)
                    .onChange(of: email) { _, _ in
                        isEdited = true
                        errorText = nil
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)

            MyButton(
                title: "Continue",
                backgroundColor: ObecnoColors.black,
                isEnabled: !email.trimmingCharacters(in: .whitespaces).isEmpty,
                isLoading: env.auth.isBusy
            ) {
                Task { await continueTapped() }
            }
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
        .padding(.horizontal, ObecnoPage.horizontal)
        .background(ObecnoColors.background.ignoresSafeArea(.container))
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func continueTapped() async {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            errorText = "Field is required"
            return
        }
        if isEdited {
            let emailOk = trimmed.contains("@") && trimmed.contains(".")
            let phoneOk = trimmed.filter(\.isNumber).count >= 7
            if !emailOk && !phoneOk {
                errorText = "Enter valid Email, Phone or ID"
                return
            }
        }
        if DebugLocalInvite.isAllowed,
           env.join.hasLocalAccount(trimmed) || env.join.hasOpenLinkInvite {
            env.auth.verifiedEmail = trimmed
            env.router.path.append(.loginPassword)
            return
        }
        if await env.auth.checkEmail(trimmed) {
            env.router.path.append(.loginPassword)
        } else {
            errorText = env.auth.errorMessage ?? "Account not found"
        }
    }
}
