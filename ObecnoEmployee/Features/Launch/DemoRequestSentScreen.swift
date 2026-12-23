import SwiftUI

struct DemoRequestSentScreen: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                ObecnoBackBar { backToOnboarding() }

                ObecnoImage(name: ObecnoAsset.demoReq, height: 200, width: 280)
                    .padding(.top, 8)

                AppText.h4("Demo Request Sent")
                    .frame(maxWidth: .infinity)

                AppText.p2("Thanks for your interest!", color: ObecnoColors.grey)
                    .frame(maxWidth: .infinity)

                AppText.p2(
                    "Our team has received your request and will contact you shortly to schedule your demo.",
                    color: ObecnoColors.grey
                )
                .frame(maxWidth: .infinity)
            }

            Spacer(minLength: 16)

            MyButton(
                title: "Close",
                backgroundColor: ObecnoColors.white,
                fontColor: ObecnoColors.black,
                borderColor: ObecnoColors.border
            ) {
                backToOnboarding()
            }
            .padding(.bottom, 8)
        }
        .padding(.horizontal, ObecnoPage.horizontal)
        .background(Color.white.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func backToOnboarding() {
        AppPreferences.shared.onboardingCompleted = false
        env.router.root = .onboarding
        env.router.path = []
    }
}
