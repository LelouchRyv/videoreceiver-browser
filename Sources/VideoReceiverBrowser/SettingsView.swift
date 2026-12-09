import SwiftUI

/// Receiver settings, stored on-device only: the endpoint in UserDefaults
/// (@AppStorage in BrowserView), the passphrase in the iOS Keychain
/// (KeychainStore). The passphrase itself is never baked into the source.
struct SettingsView: View {
    @Binding var endpoint: String
    @Binding var passphrase: String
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
                Section {
                    Text("合言葉はPC側の受け口にハッシュだけが保存され、照合されます。未設定の間は受け口が無効（503）で、キュー追加はエラーになります。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("設定")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完了") { dismiss() }
                }
            }
        }
    }
}
