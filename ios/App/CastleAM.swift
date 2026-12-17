import SwiftUI
import WebKit
import AVFoundation

@main
struct CastleAMApp: App {
    var body: some Scene {
        WindowGroup {
            ReelsView().ignoresSafeArea().preferredColorScheme(.light)
        }
    }
}

struct ReelsView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> PlayerController { PlayerController() }
    func updateUIViewController(_ controller: PlayerController, context: Context) {}
}

final class PlayerController: UIViewController, WKNavigationDelegate {
    private var browser: WKWebView!
    private var ready = false
    private var importing = false

    override func viewDidLoad() {
        super.viewDidLoad()
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        browser = WKWebView(frame: view.bounds, configuration: config)
        browser.autoresizingMask = [.flexibleHeight, .flexibleWidth]
        browser.scrollView.contentInsetAdjustmentBehavior = .never
        browser.scrollView.bounces = false
        browser.navigationDelegate = self
        view.addSubview(browser)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        NotificationCenter.default.addObserver(self, selector: #selector(deliver),
            name: UIApplication.didBecomeActiveNotification, object: nil)
        let page = Bundle.main.url(forResource: "Reels", withExtension: "html")!
        browser.loadFileURL(page, allowingReadAccessTo: page)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        deliver()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        ready = false
        webView.reload()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { return decisionHandler(.cancel) }
        if url.isFileURL && url.lastPathComponent == "Reels.html" { return decisionHandler(.allow) }
        if action.navigationType == .linkActivated && url.scheme == "https" {
            UIApplication.shared.open(url)
        }
        decisionHandler(.cancel)
    }

    @objc private func deliver() {
        guard ready, !importing, let directory = try? Inbox.folder(),
              let refs = try? Inbox.pending(in: directory), !refs.isEmpty,
              let json = try? JSONEncoder().encode(refs),
              let rows = try? JSONSerialization.jsonObject(with: json) else { return }
        importing = true
        browser.callAsyncJavaScript("return window.acceptShares(rows)", arguments: ["rows": rows],
                                    in: nil, in: .page) { [weak self] result in
            self?.importing = false
            guard case .success(let value) = result, let ids = value as? [String] else { return }
            // Ack only the exact files that the persistent library accepted.
            for ref in refs where ids.contains(ref.id) {
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(ref.id + ".json"))
            }
        }
    }
}
