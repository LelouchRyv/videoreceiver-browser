import SwiftUI

/// The app's persistent status log. Entries stay until the user clears
/// them manually (with confirmation). The refresh button pulls each
/// non-final entry's status from the receiver (GET /status).
struct LogView: View {
    @ObservedObject var logStore: LogStore
    let endpoint: String

    @State private var refreshing = false
    @State private var showClearConfirm = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if logStore.entries.isEmpty {
                    Text("ログはまだありません")
                        .foregroundStyle(.secondary)
                }
                ForEach(logStore.entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.fileName).font(.headline).lineLimit(2)
                        HStack(spacing: 8) {
                            Text(entry.state).font(.subheadline).bold()
                            if let size = entry.sizeBytes {
                                Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if !entry.detail.isEmpty {
                            Text(entry.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(entry.date, format: .dateTime.year().month().day().hour().minute())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
            .navigationTitle("状態ログ")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("閉じる") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Task { await refreshAll() }
                    } label: {
                        if refreshing { ProgressView() } else { Text("状態を更新") }
                    }
                    .disabled(refreshing)
                    Button("ログをクリア", role: .destructive) { showClearConfirm = true }
                        .disabled(logStore.entries.isEmpty)
                }
            }
            .confirmationDialog("状態ログを全て消しますか？", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("全て消す", role: .destructive) { logStore.clearAll() }
                Button("キャンセル", role: .cancel) {}
            } message: {
                Text("手動クリア以外でログが消えることはありません。この操作は取り消せません。")
            }
        }
    }

    private func refreshAll() async {
        refreshing = true
        for entry in logStore.entries where !entry.isFinal {
            guard let queueId = entry.queueId else { continue }
            guard let status = await QueueClient.fetchStatus(endpoint: endpoint, queueId: queueId) else { continue }
            let entryId = entry.id
            logStore.update(id: entryId) { target in
                switch status.status {
                case "success":
                    target.state = "完了"
                    if !status.file_name.isEmpty { target.fileName = status.file_name }
                    target.sizeBytes = status.output_size_bytes
                    target.detail = "保存先: \(status.dest_dir)"
                case "failed":
                    target.state = "失敗"
                case "skipped_duplicate":
                    target.state = "重複スキップ"
                case "running":
                    target.state = "処理中"
                default:
                    target.state = "受付済み"
                }
            }
        }
        refreshing = false
    }
}
