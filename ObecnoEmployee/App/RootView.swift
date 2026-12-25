import SwiftUI

struct RootView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        Group {
            switch env.router.root {
            case .splash:
                SplashScreen()
            case .onboarding:
                NavigationStack(path: Binding(
                    get: { env.router.path },
                    set: { env.router.path = $0 }
                )) {
                    OnboardingScreen()
                        .navigationDestination(for: AppRoute.self) { route in
                            switch route {
                            case .bookDemo:
                                BookDemoScreen()
                            case .demoRequestSent:
                                DemoRequestSentScreen()
                            case .loginEmail:
                                LoginEmailScreen()
                            case .terms:
                                LegalScreen(kind: .terms)
                            case .privacy:
                                LegalScreen(kind: .privacy)
                            default:
                                EmptyView()
                            }
                        }
                }
            case .loginEmail, .loginPassword, .forgotPassword, .bookDemo, .demoRequestSent:
                NavigationStack(path: Binding(
                    get: { env.router.path },
                    set: { env.router.path = $0 }
                )) {
                    LoginEmailScreen()
                        .navigationDestination(for: AppRoute.self) { route in
                            switch route {
                            case .loginPassword:
                                LoginPasswordScreen()
                            case .forgotPassword:
                                ForgotPasswordScreen()
                            case .bookDemo:
                                BookDemoScreen()
                            case .demoRequestSent:
                                DemoRequestSentScreen()
                            case .enablePermissions:
                                EnablePermissionsScreen()
                            case .terms:
                                LegalScreen(kind: .terms)
                            case .privacy:
                                LegalScreen(kind: .privacy)
                            default:
                                EmptyView()
                            }
                        }
                }
            case .enablePermissions:
                EnablePermissionsScreen()
            case .youveJoined:
                YouveJoinedScreen(companyName: env.join.activeCompanyName ?? "Your company") {
                    Task { await env.routeAfterLoginPreparingPermissions() }
                }
            case .deviceBlocked:
                DeviceBlockedScreen()
            case .employeeTabs:
                EmployeeTabView()
            case .managerUnsupported:
                ManagerUnsupportedScreen()
            case .terms, .privacy:
                NavigationStack {
                    LegalScreen(kind: env.router.root == .privacy ? .privacy : .terms)
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: env.router.root)
        .onChange(of: env.auth.isAuthenticated) { _, isAuth in
            if !isAuth {
                env.router.resetToLogin()
            }
        }
        .onChange(of: env.router.root) { _, root in
            if root == .loginEmail && env.auth.isAuthenticated == false {
                // stay
            }
        }
        .onOpenURL { url in
            env.handleOpenURL(url)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            env.trustedTime.captureAppClose()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            env.trustedTime.captureAppOpen()
            Task {
                await env.auth.refreshWorkspace()
                await env.sync.syncPendingData()
            }
            // Warm resume: apply staged notification tap once tabs are up.
            if env.auth.isAuthenticated, env.router.root == .employeeTabs {
                AlertNavigation.applyPendingIfNeeded(router: env.router, isReady: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .obecnoNotificationTap)) { note in
            AlertNavigation.handleNotificationTap(userInfo: note.userInfo)
            guard env.auth.isAuthenticated else { return }
            if env.router.root == .employeeTabs {
                _ = AlertNavigation.consumePending(into: env.router)
            }
            // Else Splash / routeAfterSplash will consume pendingOpen.
        }
    }
}
