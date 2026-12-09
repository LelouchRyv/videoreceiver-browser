import SwiftUI
import WebKit

final class BrowserModel: ObservableObject {
    @Published var addressText: String = ""
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false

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
        let webView = WKWebView(frame: .zero, configuration: configuration)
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

        /// The core of this app: a response the web view cannot display, or
        /// one served as an attachment, is a download. Cancel the navigation
        /// (nothing is saved on the iPhone) and hand the URL + suggested
        /// file name to the confirmation sheet instead.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            let response = navigationResponse.response
            var isAttachment = false
            if let http = response as? HTTPURLResponse,
               let disposition = http.value(forHTTPHeaderField: "Content-Disposition") {
                isAttachment = disposition.lowercased().contains("attachment")
            }
            if (isAttachment || !navigationResponse.canShowMIMEType), let url = response.url {
                decisionHandler(.cancel)
                let name = response.suggestedFilename ?? "download"
                DispatchQueue.main.async { [weak self] in
                    self?.model.onDownload?(url, name)
                }
            } else {
                decisionHandler(.allow)
            }
            syncState(webView)
        }

        /// Open target=_blank links in the same web view.
        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }
    }
}
