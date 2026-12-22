import SwiftUI

struct BrowserView: View {
    @StateObject private var model = BrowserModel()
    @StateObject private var logStore = LogStore()
    @StateObject private var favoriteStore = FavoriteStore()

    @AppStorage("vr.endpoint") private var endpoint: String = ""
    @AppStorage("vr.destDir") private var destDir: String = "D:\\VideoInbox"
    // Passphrase lives in the Keychain (KeychainStore), never UserDefaults.
    @State private var passphrase: String = KeychainStore.migrateLegacyUserDefaultsPassphrase()

    @State private var pendingDownload: PendingDownload? = nil
    @State private var showLog = false
    @State private var showSettings = false
    @State private var showFavorites = false

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            WebView(model: model)
            bottomBar
        }
        .onAppear {
            model.onDownload = { url, fileName in
                pendingDownload = PendingDownload(url: url, fileName: fileName)
            }
        }
        .sheet(item: $pendingDownload) { pending in
            DownloadSheetView(
                pending: pending, endpoint: endpoint, passphrase: passphrase,
                destDir: destDir,
                logStore: logStore, onClose: { pendingDownload = nil })
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showLog) {
            LogView(logStore: logStore, endpoint: endpoint)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(endpoint: $endpoint, passphrase: $passphrase, destDir: $destDir)
        }
        .sheet(isPresented: $showFavorites) {
            FavoritesView(store: favoriteStore) { url in
                model.load(url: url)
            }
        }
        .onChange(of: passphrase) { newValue in
            KeychainStore.savePassphrase(newValue)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button { model.goBack() } label: {
                Image(systemName: "chevron.backward")
            }
            .disabled(!model.canGoBack)
            Button { model.goForward() } label: {
                Image(systemName: "chevron.forward")
            }
            .disabled(!model.canGoForward)
            Button { model.reload() } label: {
                Image(systemName: "arrow.clockwise")
            }
            TextField("URLまたは検索", text: $model.addressText)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.go)
                .onSubmit { model.loadAddress() }
            if model.isLoading {
                ProgressView()
            }
        }
        .padding(8)
    }

    private var bottomBar: some View {
        HStack {
            Button {
                showLog = true
            } label: {
                Label("状態ログ", systemImage: "list.bullet.rectangle")
            }
            Spacer()
            Button {
                toggleFavorite()
            } label: {
                Image(systemName: isCurrentPageFavorite ? "star.fill" : "star")
            }
            .disabled(model.currentURL == nil)
            Button {
                showFavorites = true
            } label: {
                Label("お気に入り", systemImage: "star.square")
            }
            Spacer()
            Button {
                showSettings = true
            } label: {
                Label("設定", systemImage: "gearshape")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var isCurrentPageFavorite: Bool {
        guard let url = model.currentURL else { return false }
        return favoriteStore.contains(url: url)
    }

    private func toggleFavorite() {
        guard let url = model.currentURL else { return }
        if favoriteStore.contains(url: url) {
            favoriteStore.remove(url: url)
        } else {
            favoriteStore.add(title: model.pageTitle, url: url)
        }
    }
}
