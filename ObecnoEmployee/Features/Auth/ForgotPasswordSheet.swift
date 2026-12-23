import SwiftUI

/// Flutter `ForgotPasswordSheet` / `CommonBottomSheet` — presented via system `.sheet`.
struct ForgotPasswordSheet: View {
    let email: String
    var onClose: () -> Void
    var onSignIn: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 28))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(ObecnoColors.grey)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            Spacer().frame(height: 24)

            ObecnoImage(name: "forgot_pass_email", height: 100, width: 100)

            Spacer().frame(height: 20)

            AppText.h3("Check your email")

            Spacer().frame(height: 20)

            AppText.p1(
                "You will receive instruction on \(email) in a few minutes.",
                color: ObecnoColors.subText
            )
            .multilineTextAlignment(.center)
            .padding(.horizontal, 4)

            Spacer().frame(height: 40)

            MyButton(
                title: "Sign in",
                backgroundColor: ObecnoColors.black
            ) {
                onSignIn()
            }
            .padding(.horizontal, 40)
            .padding(.top, 8)
            .padding(.bottom, 20)

            AppText.p2(
                "Need help? Contact support",
                color: ObecnoColors.blue
            )

            Spacer(minLength: 12)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
        .background(ObecnoColors.white.ignoresSafeArea())
    }
}
