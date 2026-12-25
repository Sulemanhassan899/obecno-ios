import SwiftUI

struct SplashScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var opacity: Double = 0
    @State private var scale: CGFloat = 0.92
    @State private var navigated = false

    var body: some View {
        ZStack {
            // Flutter Scaffold default splash is white (not kbackground1).
            Color.white.ignoresSafeArea()
            VStack {
                ObecnoImage(
                    name: ObecnoAsset.logoMainName,
                    height: 155,
                    width: 300
                )
            }
            .opacity(opacity)
            .scaleEffect(scale)
        }
        .task {
            // Flutter: 1200ms Fade(easeIn) + Scale(easeOutBack) 0.92 → 1
            withAnimation(.easeIn(duration: 1.2)) { opacity = 1 }
            withAnimation(.timingCurve(0.34, 1.56, 0.64, 1, duration: 1.2)) { scale = 1 }

            let failSafe = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(SplashTimeouts.failSafeSeconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
                await finishSplash(fallback: true)
            }

            await resolveDestinationWithTimeout()
            failSafe.cancel()
            await finishSplash(fallback: false)
        }
    }

    @MainActor
    private func resolveDestinationWithTimeout() async {
        let started = Date()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                await env.bootstrap()
                await env.markPermissionsSetupIfOsReady()
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(SplashTimeouts.resolveSeconds * 1_000_000_000))
            }
            await group.next()
            group.cancelAll()
        }
        // Flutter waits only for the remaining 1.2s animation, then a short cap.
        let remaining = 1.2 - Date().timeIntervalSince(started)
        if remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }
        try? await Task.sleep(nanoseconds: 400_000_000)
    }

    @MainActor
    private func finishSplash(fallback: Bool) async {
        guard !navigated else { return }
        navigated = true
        if fallback {
            env.router.root = SplashTimeouts.fallbackRoute(
                isAuthenticated: env.auth.isAuthenticated,
                onboardingCompleted: AppPreferences.shared.onboardingCompleted
            )
            env.router.path = []
        } else {
            env.router.routeAfterSplash(
                isAuthenticated: env.auth.isAuthenticated,
                isManager: env.auth.homeTarget == .manager
            )
        }
        // Flutter `AlertNavigation.destinationAfterSplash` + 500ms open.
        if env.auth.isAuthenticated, env.router.root == .employeeTabs {
            try? await Task.sleep(nanoseconds: 500_000_000)
            _ = AlertNavigation.consumePending(into: env.router)
            AppDelegate.coldStartUserInfo = nil
            await env.maybeToastUnregisteredDevice(source: "APP_START")
        }
    }
}
