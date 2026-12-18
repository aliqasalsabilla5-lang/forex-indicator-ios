import UIKit
import UserNotifications

/// Jembatan Push API web ↔ APNs. Halaman web memanggil pushManager.subscribe() seperti biasa;
/// endpoint yang dikirim ke /api/push.php adalah URL APNs perangkat ini (dikenali core/push.php).
final class Push {
    static let shared = Push()
    private let d = UserDefaults.standard
    private var waiting: [(String?) -> Void] = []
    private var attempt = 0
    private(set) var permission = "default" { didSet { if permission != oldValue { onChange?() } } }
    /// status izin/langganan berubah → skrip halaman (window.__FI_NATIVE__) harus dibangun ulang
    var onChange: (() -> Void)?

    var subscribed: Bool { get { d.bool(forKey: "push.on") } set { d.set(newValue, forKey: "push.on"); onChange?() } }
    var token: String? { get { d.string(forKey: "push.token") } set { if newValue != token { d.set(newValue, forKey: "push.token"); onChange?() } } }

    /// build dari Xcode / Ad Hoc development memakai gateway sandbox; App Store & TestFlight tidak punya embedded.mobileprovision.
    private lazy var sandbox: Bool = {
        guard let p = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
              let s = try? String(contentsOfFile: p, encoding: .isoLatin1) else { return false }
        return s.range(of: #"<key>aps-environment</key>\s*<string>development</string>"#, options: .regularExpression) != nil
    }()

    var endpoint: String? {
        guard subscribed, let t = token else { return nil }
        return "https://api\(sandbox ? ".sandbox" : "").push.apple.com/3/device/\(t)"
    }

    func refreshPermission(_ done: (() -> Void)? = nil) {
        UNUserNotificationCenter.current().getNotificationSettings { s in
            DispatchQueue.main.async {
                switch s.authorizationStatus {
                case .authorized, .provisional, .ephemeral: self.permission = "granted"
                case .denied: self.permission = "denied"
                default: self.permission = "default"
                }
                done?()
            }
        }
    }

    func requestPermission(_ done: @escaping (String) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            self.refreshPermission { done(self.permission) }
        }
    }

    /// → endpoint, atau nil bila izin ditolak / APNs gagal (mis. build tanpa entitlement push)
    func subscribe(_ done: @escaping (String?) -> Void) {
        requestPermission { p in
            guard p == "granted" else { return done(nil) }
            self.waiting.append { t in
                if t != nil { self.subscribed = true }
                done(self.endpoint)
            }
            UIApplication.shared.registerForRemoteNotifications()
            self.attempt += 1
            let n = self.attempt
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { if n == self.attempt { self.didRegister(nil, timeout: true) } }
        }
    }

    func didRegister(_ t: String?, timeout: Bool = false) {
        if let t { token = t }
        if timeout && waiting.isEmpty { return }
        let w = waiting; waiting = []
        w.forEach { $0(t) }
    }
}
