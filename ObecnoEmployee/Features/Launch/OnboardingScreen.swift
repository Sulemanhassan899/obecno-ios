import SwiftUI

struct OnboardingScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var page = 0
    @State private var autoScrollTask: Task<Void, Never>?
    @State private var activeFill: CGFloat = 0

    private let pages: [(title: String, subtitle: String, image: String)] = [
        ("Attendance Simplified",
         "Track attendance across all locations or remote teams in one clear, organized view.",
         ObecnoAsset.onboarding1),
        ("Check In & Out",
         "Clock in, take breaks, and check out with a simple tap — accurate, fast, and location-aware.",
         ObecnoAsset.onboarding2),
        ("Office & Locations",
         "Offices, branches, and remote sites so attendance is always tracked from the right place.",
         ObecnoAsset.onboarding3),
        ("See Attendance Clearly",
         "Daily records, late check-ins, absences, and working days in one clean view.",
         ObecnoAsset.onboarding4),
        ("Secure Device Access",
         "Approve trusted phones, and prevent attendance from unknown devices.",
         ObecnoAsset.onboarding5),
    ]

    var body: some View {
        VStack(spacing: 16) {
            progressBar

            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { idx in
                    VStack(spacing: 16) {
                        AppText.h2(pages[idx].title, family: ObecnoFont.arvo)
                        AppText.p1(pages[idx].subtitle)
                        ObecnoImage(name: pages[idx].image)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                    }
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            MyButton(
                title: "Already have an account",
                backgroundColor: ObecnoColors.primaryButton
            ) {
                AppPreferences.shared.onboardingCompleted = true
                env.router.root = .loginEmail
                env.router.path = []
            }

            MyButton(
                title: "Book a demo",
                trailingAsset: ObecnoAsset.rightArrow
            ) {
                AppPreferences.shared.onboardingCompleted = true
                env.router.path.append(.bookDemo)
            }

            termsFooter
                .padding(.bottom, 2)
        }
        .padding(.horizontal, 16)
        .background(Color.white.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        // Kill NavigationStack / safe-area top inset so progress hugs the status bar.
        .safeAreaPadding(.top, 0)
        .onAppear {
            startAutoScroll()
            restartActiveFill()
        }
        .onChange(of: page) { _, _ in restartActiveFill() }
        .onDisappear { autoScrollTask?.cancel() }
    }

    private var progressBar: some View {
        HStack(spacing: 0) {
            ForEach(pages.indices, id: \.self) { idx in
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(ObecnoColors.greyContainer)
                        if idx < page {
                            Capsule().fill(ObecnoColors.primary)
                        } else if idx == page {
                            Capsule()
                                .fill(ObecnoColors.primary)
                                .frame(width: geo.size.width * activeFill)
                        }
                    }
                }
                .frame(height: 4)
                .padding(.horizontal, 4)
            }
        }
    }

    private var termsFooter: some View {
        // Flutter CustomRichText: grey body + underlined grey links
        Text(termsAttributed)
            .font(ObecnoFont.poppins(14))
            .multilineTextAlignment(.center)
            .environment(\.openURL, OpenURLAction { url in
                if url.absoluteString == "obecno://terms" {
                    env.router.path.append(.terms)
                } else if url.absoluteString == "obecno://privacy" {
                    env.router.path.append(.privacy)
                }
                return .handled
            })
    }

    private var termsAttributed: AttributedString {
        var text = AttributedString("By continuing, you agree to accept our ")
        text.foregroundColor = ObecnoColors.black
        var terms = AttributedString("Terms of Use")
        terms.foregroundColor = ObecnoColors.primary
        terms.link = URL(string: "obecno://terms")
        var mid = AttributedString(" and ")
        mid.foregroundColor = ObecnoColors.black
        var privacy = AttributedString("Privacy policy")
        privacy.foregroundColor = ObecnoColors.primary
        privacy.link = URL(string: "obecno://privacy")
        var end = AttributedString(".")
        end.foregroundColor = ObecnoColors.black
        return text + terms + mid + privacy + end
    }

    private func restartActiveFill() {
        activeFill = 0
        withAnimation(.easeInOut(duration: 2.5)) {
            activeFill = 1
        }
    }

    private func startAutoScroll() {
        autoScrollTask?.cancel()
        autoScrollTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 1)) {
                    page = (page + 1) % pages.count
                }
            }
        }
    }
}
