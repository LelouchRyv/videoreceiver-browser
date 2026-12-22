import SwiftUI

/// Receiver settings, stored on-device only: the endpoint in UserDefaults
/// (@AppStorage in BrowserView), the passphrase in the iOS Keychain
/// (KeychainStore). The passphrase itself is never baked into the source.
struct SettingsView: View {
    @Binding var endpoint: String
    @Binding var passphrase: String
    @Binding var destDir: String
    @State private var storageText: String? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("受け口（PC）") {
                    TextField("http://<PCのTailscaleアドレス>:47822", text: $endpoint)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("合言葉", text: $passphrase)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("保存先フォルダ") {
                    TextField("D:\\VideoInbox", text: $destDir)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text("Dドライブ配下のみ指定できます。フォルダが無ければPC側で作成されます。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let storageText {
                        Text(storageText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    Text("合言葉はPC側の受け口にハッシュだけが保存され、照合されます。未設定の間は受け口が無効（503）で、キュー追加はエラーになります。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("設定")
            .task {
                if let storage = await QueueClient.fetchStorage(
                    endpoint: endpoint, passphrase: passphrase),
                   let free = storage.free_bytes {
                    let drive = storage.drive ?? "Dドライブ"
                    let freeText = ByteCountFormatter.string(
                        fromByteCount: free, countStyle: .file)
                    storageText = "\(drive) 空き \(freeText)"
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完了") { dismiss() }
                }
            }
        }
    }
}
