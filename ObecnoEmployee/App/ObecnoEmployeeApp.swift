import SwiftUI
import UIKit
import UserNotifications

@main
struct ObecnoEmployeeApp: App {
    @State private var env = AppEnvironment()
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(env)
                .preferredColorScheme(.light)
        }
    }
}

#if targetEnvironment(simulator)
/// Forces the iOS Simulator soft keyboard even when a Mac keyboard is attached.
enum SimulatorSoftwareKeyboard {
    static func enable() {
        let app = UIApplication.shared
        let attach = NSSelectorFromString("_setHardwareKeyboardAttached:")
        if app.responds(to: attach),
           let method = class_getInstanceMethod(UIApplication.self, attach) {
            typealias Fn = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(method_getImplementation(method), to: Fn.self)(app, attach, false)
        }
        if let cls = NSClassFromString("UIKeyboardImpl") as? NSObject.Type {
            let sharedSel = NSSelectorFromString("sharedInstance")
            if cls.responds(to: sharedSel),
               let keyboard = (cls as AnyObject).perform(sharedSel)?.takeUnretainedValue() as? NSObject {
                let minSel = NSSelectorFromString("setAutomaticMinimizationEnabled:")
                if keyboard.responds(to: minSel),
                   let method = class_getInstanceMethod(object_getClass(keyboard) ?? type(of: keyboard), minSel)
                    ?? class_getInstanceMethod(type(of: keyboard), minSel) {
                    typealias Fn = @convention(c) (AnyObject, Selector, Bool) -> Void
                    unsafeBitCast(method_getImplementation(method), to: Fn.self)(keyboard, minSel, false)
                }
            }
        }
    }
}
#endif

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Cold-start tap payload — Splash / RootView consume via `AlertNavigation`.
    static var coldStartUserInfo: [AnyHashable: Any]?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        #if targetEnvironment(simulator)
        SimulatorSoftwareKeyboard.enable()
        #endif
        // Cold-start local notification taps are delivered via
        // `userNotificationCenter(_:didReceive:)` shortly after launch.
        _ = launchOptions
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        Self.postReminderDelivered(notification)
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let notification = response.notification
        let userInfo = Self.tapUserInfo(from: notification)
        Self.postReminderDelivered(notification)
        // Always stage — Splash (cold) or RootView (warm) consumes pendingOpen.
        Self.coldStartUserInfo = userInfo
        AlertNavigation.handleNotificationTap(userInfo: userInfo)
        NotificationCenter.default.post(
            name: .obecnoNotificationTap,
            object: nil,
            userInfo: userInfo
        )
        completionHandler()
    }

    private static func tapUserInfo(from notification: UNNotification) -> [AnyHashable: Any] {
        var info = notification.request.content.userInfo
        info["id"] = notification.request.identifier
        info["title"] = notification.request.content.title
        info["body"] = notification.request.content.body
        if info["payload"] == nil, let type = info["type"] as? String {
            if let reminder = ReminderType(rawValue: type) {
                info["payload"] = reminder.storageKey
            }
        }
        return info
    }

    private static func postReminderDelivered(_ notification: UNNotification) {
        var info = notification.request.content.userInfo
        info["id"] = notification.request.identifier
        info["title"] = notification.request.content.title
        info["body"] = notification.request.content.body
        NotificationCenter.default.post(
            name: .obecnoReminderDelivered,
            object: nil,
            userInfo: info
        )
    }
}

extension Notification.Name {
    static let obecnoNotificationTap = Notification.Name("obecnoNotificationTap")
}
