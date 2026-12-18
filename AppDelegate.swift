import UIKit
import UserNotifications

let appBase = URL(string: "https://app.forexindicator.app")!

@main
final class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        if Push.shared.subscribed { app.registerForRemoteNotifications() } // token APNs bisa berganti
        return true
    }

    func application(_: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        Push.shared.didRegister(token.map { String(format: "%02x", $0) }.joined())
    }

    func application(_: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Push.shared.didRegister(nil)
    }

    // notifikasi tetap tampil saat aplikasi terbuka (sama seperti Web Push di browser)
    func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        done([.banner, .list, .sound])
    }

    // ketuk notifikasi → buka halamannya (url = path di domain aplikasi, lihat push_payload di server)
    func userNotificationCenter(_: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        WebViewController.open(path: r.notification.request.content.userInfo["url"] as? String ?? "/")
        done()
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo _: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: scene)
        w.rootViewController = WebViewController.shared
        w.makeKeyAndVisible()
        window = w
        if let item = options.shortcutItem { WebViewController.open(path: item.type) }
        else if let n = options.notificationResponse { WebViewController.open(path: n.notification.request.content.userInfo["url"] as? String ?? "/") }
    }

    // Quick Actions ikon aplikasi (Info.plist UIApplicationShortcutItems: type = path tujuan)
    func windowScene(_: UIWindowScene, performActionFor item: UIApplicationShortcutItem, completionHandler done: @escaping (Bool) -> Void) {
        WebViewController.open(path: item.type)
        done(true)
    }

    func sceneDidBecomeActive(_: UIScene) { Push.shared.refreshPermission() }
}
