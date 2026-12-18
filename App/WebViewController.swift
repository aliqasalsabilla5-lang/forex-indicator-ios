import UIKit
import WebKit
import Network
import UserNotifications

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply, WKDownloadDelegate {
    static let shared = WebViewController()
    private static let bg = UIColor(red: 6 / 255, green: 7 / 255, blue: 8 / 255, alpha: 1)

    private var web: WKWebView!
    private let offline = OfflineView()
    private let monitor = NWPathMonitor()
    private var pending: URL?          // tujuan dari notifikasi / Quick Action sebelum web view siap
    private var started = false

    /// path "/robot/" atau "/#chart" di domain aplikasi; selain itu dibuka beranda
    static func open(path: String) {
        let ok = path.hasPrefix("/") && !path.hasPrefix("//")
        let url = URL(string: ok ? path : "/", relativeTo: appBase)?.absoluteURL ?? appBase
        let vc = shared
        if vc.started { vc.web.load(URLRequest(url: url)) } else { vc.pending = url }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Self.bg
        offline.retry = { [weak self] in self?.reload() }
        offline.isHidden = true
        // izin notifikasi harus diketahui sebelum skrip halaman berjalan (Notification.permission sinkron)
        Push.shared.refreshPermission { [weak self] in self?.start() }
        monitor.pathUpdateHandler = { [weak self] p in
            DispatchQueue.main.async { if p.status == .satisfied, self?.offline.isHidden == false { self?.reload() } }
        }
        monitor.start(queue: .main)
    }

    private func start() {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []          // bunyi alert harga
        cfg.applicationNameForUserAgent = "Mobile/15E148 FIiOS/" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1")
        cfg.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "fiNative")
        installScript(cfg.userContentController)
        // halaman berikutnya harus melihat status terbaru (mis. logout setelah notifikasi dinyalakan → web melepas token di server)
        Push.shared.onChange = { [weak self] in if let c = self?.web?.configuration.userContentController { self?.installScript(c) } }

        web = WKWebView(frame: view.bounds, configuration: cfg)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.isOpaque = false
        web.backgroundColor = Self.bg
        web.scrollView.backgroundColor = Self.bg
        web.allowsBackForwardNavigationGestures = true
        web.navigationDelegate = self
        web.uiDelegate = self
        let refresh = UIRefreshControl()
        refresh.tintColor = .white
        refresh.addTarget(self, action: #selector(pulled(_:)), for: .valueChanged)
        web.scrollView.refreshControl = refresh
        view.addSubview(web)
        offline.frame = view.bounds
        offline.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(offline)

        started = true
        web.load(URLRequest(url: pending ?? URL(string: "/?src=ios", relativeTo: appBase)!.absoluteURL))
        pending = nil
    }

    private lazy var shim = (try? String(contentsOf: Bundle.main.url(forResource: "bridge", withExtension: "js")!, encoding: .utf8)) ?? ""

    private func installScript(_ c: WKUserContentController) {
        let state: [String: String] = ["perm": Push.shared.permission, "ep": Push.shared.endpoint ?? ""]
        let json = String(data: try! JSONSerialization.data(withJSONObject: state), encoding: .utf8)!
        c.removeAllUserScripts()
        c.addUserScript(WKUserScript(source: "window.__FI_NATIVE__=\(json);\n" + shim, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    @objc private func pulled(_ r: UIRefreshControl) { reload(); r.endRefreshing() }

    private func reload() {
        offline.isHidden = true
        if web.url == nil { web.load(URLRequest(url: appBase)) } else { web.reload() }
    }

    // MARK: jembatan JS (bridge.js)

    func userContentController(_: WKUserContentController, didReceive msg: WKScriptMessage, replyHandler reply: @escaping (Any?, String?) -> Void) {
        guard msg.frameInfo.isMainFrame, msg.frameInfo.securityOrigin.protocol == "https", isOwn(host: msg.frameInfo.securityOrigin.host),
              let m = msg.body as? [String: Any], let op = m["op"] as? String else { return reply(nil, "ditolak") }
        let push = Push.shared
        switch op {
        case "perm": push.requestPermission { reply($0, nil) }
        case "subscribe": push.subscribe { reply($0 ?? NSNull(), nil) }
        case "unsubscribe": push.subscribed = false; reply(true, nil)
        case "notify":
            let c = UNMutableNotificationContent()
            c.title = m["title"] as? String ?? ""
            c.body = m["body"] as? String ?? ""
            c.sound = .default
            c.userInfo = ["url": m["url"] as? String ?? "/"]
            let tag = (m["tag"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: tag, content: c, trigger: nil))
            reply(true, nil)
        default: reply(nil, "op tidak dikenal")
        }
    }

    // MARK: navigasi

    private func own(_ u: URL) -> Bool { isOwn(host: u.host ?? "") }

    private func isOwn(host h: String) -> Bool {
        ["forexindicator.app", "forex-indicator.net"].contains { h == $0 || h.hasSuffix("." + $0) }
    }

    func webView(_: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if a.shouldPerformDownload { return decisionHandler(.download) }   // <a download> (gambar chart, kartu P&L)
        guard let u = a.request.url, let scheme = u.scheme?.lowercased() else { return decisionHandler(.allow) }
        if ["about", "blob", "data"].contains(scheme) || a.targetFrame?.isMainFrame == false || own(u) { return decisionHandler(.allow) }
        // tautan luar (broker, WhatsApp, Telegram, mailto) → Safari / aplikasinya
        if !["http", "https"].contains(scheme) || a.navigationType == .linkActivated {
            UIApplication.shared.open(u)
            return decisionHandler(.cancel)
        }
        decisionHandler(.allow)
    }

    func webView(_: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(r.canShowMIMEType ? .allow : .download)
    }

    func webView(_: WKWebView, navigationAction _: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
    func webView(_: WKWebView, navigationResponse _: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self }

    // hanya kegagalan membuka halaman karena jaringan; error setelah halaman tampil tidak menutup halaman
    func webView(_: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError e: Error) {
        let e = e as NSError
        let net = [NSURLErrorNotConnectedToInternet, NSURLErrorTimedOut, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
                   NSURLErrorNetworkConnectionLost, NSURLErrorDNSLookupFailed, NSURLErrorInternationalRoamingOff, NSURLErrorDataNotAllowed]
        if e.domain == NSURLErrorDomain && net.contains(e.code) { offline.isHidden = false }
    }

    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.reload() }

    // target=_blank / window.open
    func webView(_ w: WKWebView, createWebViewWith _: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures _: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url { if own(u) { w.load(URLRequest(url: u)) } else { UIApplication.shared.open(u) } }
        return nil
    }

    // MARK: dialog JS

    func webView(_: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame _: WKFrameInfo, completionHandler done: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in done() })
        present(a, animated: true)
    }

    func webView(_: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame _: WKFrameInfo, completionHandler done: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Batal", style: .cancel) { _ in done(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in done(true) })
        present(a, animated: true)
    }

    func webView(_: WKWebView, runJavaScriptTextInputPanelWithPrompt p: String, defaultText t: String?, initiatedByFrame _: WKFrameInfo, completionHandler done: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: p, preferredStyle: .alert)
        a.addTextField { $0.text = t }
        a.addAction(UIAlertAction(title: "Batal", style: .cancel) { _ in done(nil) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in done(a.textFields?.first?.text) })
        present(a, animated: true)
    }

    // MARK: unduhan → lembar Bagikan (Simpan ke Foto / Files / kirim)

    private var downloads: [WKDownload: URL] = [:]

    func download(_ d: WKDownload, decideDestinationUsing _: URLResponse, suggestedFilename name: String, completionHandler done: @escaping (URL?) -> Void) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name.isEmpty ? "forex-indicator" : name)
        downloads[d] = url
        done(url)
    }

    func downloadDidFinish(_ d: WKDownload) {
        guard let url = downloads.removeValue(forKey: d) else { return }
        let s = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        s.popoverPresentationController?.sourceView = view
        s.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        present(s, animated: true)
    }

    func download(_ d: WKDownload, didFailWithError _: Error, resumeData _: Data?) { downloads[d] = nil }
}

/// Layar offline native: tampil saat halaman gagal dimuat, otomatis muat ulang saat jaringan kembali.
final class OfflineView: UIView {
    var retry: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 6 / 255, green: 7 / 255, blue: 8 / 255, alpha: 1)
        let icon = UIImageView(image: UIImage(systemName: "wifi.slash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)))
        icon.tintColor = .secondaryLabel
        let title = UILabel()
        title.text = "Tidak ada koneksi"
        title.font = .preferredFont(forTextStyle: .title2)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = .white
        let body = UILabel()
        body.text = "Harga dan chart butuh internet. Kami akan memuat ulang otomatis saat koneksi kembali."
        body.font = .preferredFont(forTextStyle: .body)
        body.adjustsFontForContentSizeCategory = true
        body.textColor = .secondaryLabel
        body.numberOfLines = 0
        body.textAlignment = .center
        var c = UIButton.Configuration.filled()
        c.title = "Coba lagi"
        c.cornerStyle = .large
        let button = UIButton(configuration: c, primaryAction: UIAction { [weak self] _ in self?.retry?() })
        let stack = UIStackView(arrangedSubviews: [icon, title, body, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.setCustomSpacing(24, after: body)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: readableContentGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: readableContentGuide.trailingAnchor, constant: -16),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}
