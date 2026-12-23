import SwiftUI

struct SplashScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var opacity: Double = 0
    @State private var scale: CGFloat = 0.92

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
            await env.bootstrap()
            // Cap splash wait — animation already ~1.2s; avoid extra multi-second blank.
            try? await Task.sleep(nanoseconds: 400_000_000)
            env.router.routeAfterSplash(
                isAuthenticated: env.auth.isAuthenticated,
                isManager: env.auth.homeTarget == .manager
            )
            // Flutter `AlertNavigation.destinationAfterSplash` + 500ms open.
            if env.auth.isAuthenticated, env.router.root == .employeeTabs {
                try? await Task.sleep(nanoseconds: 500_000_000)
                _ = AlertNavigation.consumePending(into: env.router)
                AppDelegate.coldStartUserInfo = nil
            }
        }
    }
}
