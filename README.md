# VideoReceiverBrowser (iOS prototype)

A thin WKWebView browser for VideoReceiver. When a page response turns
into a download, the app cancels the navigation (nothing is saved on the
iPhone), shows its own DuckDuckGo-style confirmation sheet (file name +
size), and on "PCキューに追加" posts the URL to the PC-side receiver,
which queues the download into `D:\VideoInbox` on the PC.

## Layout

- `project.yml` — XcodeGen project definition (source of truth; the
  .xcodeproj is generated, never edited by hand).
- `Sources/VideoReceiverBrowser/` — SwiftUI app.
  - `WebView.swift` — download detection in
    `decidePolicyFor navigationResponse` (cannot-show-MIME or
    `Content-Disposition: attachment`).
  - `DownloadSheetView.swift` — confirmation sheet.
  - `QueueClient.swift` — POST /queue, GET /status, HEAD size lookup.
  - `LogView.swift` / `LogStore.swift` — persistent on-device status log,
    removed only by manual clear (with confirmation).
  - `SettingsView.swift` — receiver endpoint + passphrase (stored
    on-device only; never baked into the source).
  - `KeychainStore.swift` — the passphrase is kept in the iOS Keychain
    (the endpoint alone stays in UserDefaults). A legacy UserDefaults
    copy from an earlier build is migrated and deleted on first run.
- `scripts/make_icon.py` — generates the placeholder app icon in CI
  (stdlib only), keeping this repository text-only.
- `.github/workflows/build-ipa.yml` — macOS runner builds an unsigned
  IPA (`CODE_SIGNING_ALLOWED=NO`) and publishes it to the
  `latest-unsigned` GitHub release for SideStore sideloading.

## Build

```sh
brew install xcodegen
python3 scripts/make_icon.py
xcodegen generate
xcodebuild -project VideoReceiverBrowser.xcodeproj \
  -scheme VideoReceiverBrowser -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

## Receiver contract

- `POST /queue` with `Authorization: Bearer <passphrase>` and JSON
  `{"url": "...", "file_name": "..."}` → `{"result": "accepted",
  "queue_id": "..."}`. If the PC is unreachable the request itself
  fails, and the app reports `pc_unreachable`. If no passphrase is
  configured on the PC, the receiver answers 503 and accepts nothing.
- `GET /status?id=<queue_id>` → `{"status": ..., "file_name": ...,
  "output_size_bytes": ..., "dest_dir": ...}`.
