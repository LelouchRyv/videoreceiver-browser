import Foundation
import WebKit

/// Minimal ad / popunder defenses.
///
/// The hosting sites this app is used on typically hijack every click with
/// `window.open` popunders. Three layers, deliberately narrow so legitimate
/// navigation and file-host redirects keep working:
///
/// 1. New-window requests (target=_blank / window.open) are only honored for
///    the same registrable domain or for URLs that look like file downloads.
///    Cross-domain normal pages — the popunder signature — are ignored.
/// 2. Navigations to known ad / popunder network domains are cancelled.
/// 3. A WKContentRuleList blocks ad-network script loads, which stops many
///    popunder scripts from ever running.
enum AdBlock {

    // MARK: - Domain lists

    /// Known ad / popunder / push network domains. Kept intentionally small:
    /// these are networks, not file hosts, so blocking them does not break
    /// download flows.
    static let blockedDomains: [String] = [
        "popads.net",
        "popcash.net",
        "popmyads.com",
        "popunder.net",
        "propellerads.com",
        "propu.sh",
        "adsterra.com",
        "hilltopads.net",
        "clickadu.com",
        "clickaine.com",
        "adcash.com",
        "ad-maven.com",
        "galaksion.com",
        "rollerads.com",
        "richpush.co",
        "push.house",
        "evadav.com",
        "exoclick.com",
        "juicyads.com",
        "trafficjunky.net",
        "realsrv.com",
        "tsyndicate.com",
        "a-ads.com",
        "adskeeper.com",
        "mgid.com",
        "taboola.com",
        "outbrain.com",
        "revcontent.com",
        "zergnet.com",
        "doubleclick.net",
        "googlesyndication.com",
        "googleadservices.com",
        "adnxs.com",
        "criteo.com",
        "smartadserver.com",
        "rubiconproject.com",
        "pubmatic.com",
        "openx.net",
        "indexww.com",
        "33across.com",
        "sharethrough.com",
        "media.net",
    ]

    /// Extensions that indicate a direct file download. A main-frame
    /// navigation or new-window request for one of these is turned into
    /// the confirmation sheet by the download detection in WebView.swift
    /// instead of being loaded (which would just start playback).
    static let downloadExtensions: Set<String> = [
        "mp4", "mkv", "webm", "avi", "mov", "m4v", "ts", "m3u8",
        "mp3", "m4a", "flac", "wav", "ogg",
        "zip", "rar", "7z", "tar", "gz", "xz",
        "pdf", "epub", "iso", "dmg", "pkg", "apk", "ipa",
    ]

    // MARK: - Checks

    /// True when the URL points at a known ad / popunder network.
    static func isBlockedDomain(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return blockedDomains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// True when the URL path ends in a download-like extension.
    static func looksLikeDownload(_ url: URL) -> Bool {
        downloadExtensions.contains(url.pathExtension.lowercased())
    }

    /// Whether a new-window request (target=_blank / window.open) may be
    /// loaded into the single web view. Same registrable domain and
    /// download-like URLs pass; everything else is treated as a popunder
    /// and ignored.
    static func shouldAllowNewWindow(url: URL, currentURL: URL?) -> Bool {
        guard url.scheme == "http" || url.scheme == "https" else { return false }
        if isBlockedDomain(url) { return false }
        if looksLikeDownload(url) { return true }
        guard let currentHost = currentURL?.host,
              let newHost = url.host else { return false }
        return registrableDomain(of: currentHost) == registrableDomain(of: newHost)
    }

    /// Naive registrable-domain extraction (last two labels, or three for
    /// common multi-part public suffixes). Good enough for comparing whether
    /// two hosts belong to the same site.
    static func registrableDomain(of host: String) -> String {
        let labels = host.lowercased().split(separator: ".").map(String.init)
        guard labels.count > 2 else { return labels.joined(separator: ".") }
        let multiPartSuffixes: Set<String> = [
            "co.jp", "or.jp", "ne.jp", "ac.jp", "go.jp",
            "co.uk", "org.uk", "com.au", "net.au", "co.nz",
            "com.br", "com.cn", "com.tw", "co.kr", "com.hk",
        ]
        let lastTwo = labels.suffix(2).joined(separator: ".")
        if multiPartSuffixes.contains(lastTwo) {
            return labels.suffix(3).joined(separator: ".")
        }
        return lastTwo
    }

    // MARK: - Content rule list

    /// Compiles a WKContentRuleList that blocks script loads from the ad
    /// networks above and installs it on the web view. Failure is non-fatal:
    /// the other two layers still apply.
    static func installContentRuleList(on webView: WKWebView) {
        let rules: [[String: Any]] = blockedDomains.map { domain in
            let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
            return [
                "trigger": [
                    "url-filter": ".*://([^/]*\\.)?\(escaped)/.*",
                    "resource-type": ["script"],
                ],
                "action": ["type": "block"],
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: rules),
              let json = String(data: data, encoding: .utf8) else { return }
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "adblock-v1",
            encodedContentRuleList: json
        ) { ruleList, _ in
            guard let ruleList else { return }
            DispatchQueue.main.async {
                webView.configuration.userContentController.add(ruleList)
            }
        }
    }
}
