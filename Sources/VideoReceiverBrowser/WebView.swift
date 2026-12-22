import SwiftUI
import WebKit

final class BrowserModel: ObservableObject {
    @Published var addressText: String = ""
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
    @Published var currentURL: URL? = nil
    @Published var pageTitle: String = ""

    weak var webView: WKWebView?
    /// Called when a navigation response turns out to be a download.
    var onDownload: ((URL, String) -> Void)?

    func attach(_ webView: WKWebView) {
        self.webView = webView
    }

    func loadAddress() {
        let text = addressText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = Self.resolve(text) else { return }
        webView?.load(URLRequest(url: url))
    }

    func load(url: URL) {
        addressText = url.absoluteString
        webView?.load(URLRequest(url: url))
    }

    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }
    func reload() { webView?.reload() }

    /// Turns address-bar text into a URL. Bare host names get https://,
    /// anything else becomes a DuckDuckGo search.
    static func resolve(_ text: String) -> URL? {
        if let url = URL(string: text), url.scheme == "http" || url.scheme == "https" {
            return url
        }
        let looksLikeHost = !text.contains(" ") && text.contains(".")
        if looksLikeHost {
            return URL(string: "https://" + text)
        }
        var components = URLComponents(string: "https://duckduckgo.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: text)]
        return components?.url
    }
}

struct WebView: UIViewRepresentable {
    @ObservedObject var model: BrowserModel

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        // Scripts must not open windows on their own; genuine target=_blank
        // requests still reach the UI delegate and are filtered there.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let webView = WKWebView(frame: .zero, configuration: configuration)
        AdBlock.installContentRuleList(on: webView)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        model.attach(webView)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let model: BrowserModel

        init(model: BrowserModel) {
            self.model = model
        }

        private func syncState(_ webView: WKWebView) {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.model.canGoBack = webView.canGoBack
                self.model.canGoForward = webView.canGoForward
                self.model.isLoading = webView.isLoading
                if let url = webView.url {
                    self.model.addressText = url.absoluteString
                }
                self.model.currentURL = webView.url
                self.model.pageTitle = webView.title ?? ""
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            syncState(webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            syncState(webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            syncState(webView)
        }

        // MARK: - Download detection helpers

        /// Only http/https URLs can be handed to the PC queue. blob: and
        /// data: downloads exist only inside this web view, so they are
        /// deliberately out of scope (no sheet, nothing queued).
        private static func isQueueable(_ url: URL) -> Bool {
            url.scheme == "http" || url.scheme == "https"
        }

        /// File name from the URL's last path component, percent-decoded.
        private static func fileName(for url: URL) -> String {
            let last = url.lastPathComponent
            if !last.isEmpty, last != "/" {
                return last.removingPercentEncoding ?? last
            }
            return "download"
        }

        /// Hands a detected download to the confirmation sheet. The sheet
        /// still asks before anything is queued; nothing is saved locally.
        private func presentDownload(url: URL, fileName: String) {
            DispatchQueue.main.async { [weak self] in
                self?.model.onDownload?(url, fileName)
            }
        }

        /// The core of this app: a response the web view cannot display, one
        /// served as an attachment, or a main-frame video/audio response is
        /// a download. The media case matters because WKWebView *can* play
        /// mp4 etc. inline — without it, sites whose download button ends
        /// in a plain media URL just start playback and no sheet appears.
        /// Sub-frame media (embedded players) is left alone. Cancel the
        /// navigation (nothing is saved on the iPhone) and hand the URL +
        /// suggested file name to the confirmation sheet instead.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            let response = navigationResponse.response
            var isAttachment = false
            if let http = response as? HTTPURLResponse,
               let disposition = http.value(forHTTPHeaderField: "Content-Disposition") {
                isAttachment = disposition.lowercased().contains("attachment")
            }
            let mimeType = response.mimeType?.lowercased() ?? ""
            // blob:/data: media stays playable as before; it cannot be
            // queued, so it is not treated as a download here.
            let isMainFrameMedia = navigationResponse.isForMainFrame
                && (response.url.map(Self.isQueueable) ?? false)
                && (mimeType.hasPrefix("video/") || mimeType.hasPrefix("audio/"))
            if isAttachment || !navigationResponse.canShowMIMEType || isMainFrameMedia {
                decisionHandler(.cancel)
                if let url = response.url, Self.isQueueable(url) {
                    var name = response.suggestedFilename ?? ""
                    if name.isEmpty || name == "Unknown" {
                        name = Self.fileName(for: url)
                    }
                    presentDownload(url: url, fileName: name)
                }
            } else {
                decisionHandler(.allow)
            }
            syncState(webView)
        }

        /// Block navigations to known ad / popunder networks. A main-frame
        /// navigation to a media/file extension is a download even before
        /// the response arrives (address-bar entry, link tap, JS location
        /// change all land here), so show the sheet immediately instead of
        /// letting the web view start playing the file. Back/forward and
        /// reload keep their existing behavior. Everything else (including
        /// file-host redirect chains and HTML pages) is allowed; downloads
        /// without a tell-tale extension are still caught by the
        /// navigationResponse policy above.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            if AdBlock.isBlockedDomain(url) {
                decisionHandler(.cancel)
                return
            }
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? false
            let isHistoryOrReload = navigationAction.navigationType == .backForward
                || navigationAction.navigationType == .reload
            if isMainFrame, !isHistoryOrReload, Self.isQueueable(url),
               AdBlock.looksLikeDownload(url) {
                decisionHandler(.cancel)
                presentDownload(url: url, fileName: Self.fileName(for: url))
                return
            }
            decisionHandler(.allow)
        }

        /// New-window requests (target=_blank / window.open) pointing at a
        /// media/file URL go straight to the confirmation sheet — loading
        /// them into the web view would just start playback. Same-site
        /// normal pages are loaded into the single web view as before.
        /// Cross-domain normal pages are the popunder signature — ignoring
        /// them keeps the current page in place instead of being replaced
        /// by an ad page on every click.
        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                if Self.isQueueable(url), !AdBlock.isBlockedDomain(url),
                   AdBlock.looksLikeDownload(url) {
                    presentDownload(url: url, fileName: Self.fileName(for: url))
                } else if AdBlock.shouldAllowNewWindow(url: url, currentURL: webView.url) {
                    webView.load(URLRequest(url: url))
                }
            }
            return nil
        }
    }
}
