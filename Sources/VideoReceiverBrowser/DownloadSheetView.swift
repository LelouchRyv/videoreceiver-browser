import SwiftUI

struct PendingDownload: Identifiable {
    let id = UUID()
    let url: URL
    let fileName: String
}

/// DuckDuckGo-style confirmation sheet: file name + size, and the only
/// actions are "add to PC queue" or cancel. Nothing is ever saved to the
/// iPhone automatically.
struct DownloadSheetView: View {
    let pending: PendingDownload
    let endpoint: String
    let passphrase: String
    let destDir: String
    @ObservedObject var logStore: LogStore
    var onClose: () -> Void

    @State private var sizeBytes: Int64? = nil
    @State private var sizeLoaded = false
    @State private var sending = false
    @State private var resultMessage: String? = nil
    @State private var resultIsError = false
    @State private var probedFileName: String? = nil
    @State private var storageText: String? = nil

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 8)
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text(probedFileName ?? pending.fileName)
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(3)
            Text(sizeText)
                .foregroundStyle(.secondary)
            VStack(spacing: 4) {
                Text("保存先: \(destDir)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let storageText {
                    Text(storageText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let resultMessage {
                Text(resultMessage)
                    .font(.subheadline)
                    .foregroundStyle(resultIsError ? .red : .green)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            if resultMessage == nil {
                Button {
                    Task { await addToQueue() }
                } label: {
                    if sending {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Text("PCキューに追加")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(sending)
                Button("キャンセル", role: .cancel) { onClose() }
                    .frame(maxWidth: .infinity)
                    .controlSize(.large)
                    .disabled(sending)
            } else {
                Button("閉じる") { onClose() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(24)
        .task {
            async let storageResult = QueueClient.fetchStorage(
                endpoint: endpoint, passphrase: passphrase)
            // Real size/name from the PC receiver first; fall back to a
            // direct HEAD, then to "PC側で取得" as before.
            if let probed = await QueueClient.probe(
                endpoint: endpoint, passphrase: passphrase,
                url: pending.url, fileName: pending.fileName) {
                if let name = probed.file_name, !name.isEmpty {
                    probedFileName = name
                }
                sizeBytes = probed.size_bytes
            }
            if sizeBytes == nil {
                sizeBytes = await QueueClient.fetchSize(url: pending.url)
            }
            sizeLoaded = true
            if let storage = await storageResult, let free = storage.free_bytes {
                let drive = storage.drive ?? "Dドライブ"
                let freeText = ByteCountFormatter.string(
                    fromByteCount: free, countStyle: .file)
                storageText = "\(drive) 空き \(freeText)"
            }
        }
    }

    private var sizeText: String {
        if let sizeBytes {
            return ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
        }
        return sizeLoaded ? "容量はPC側で取得" : "容量を確認中…"
    }

    private func addToQueue() async {
        sending = true
        let result = await QueueClient.addToQueue(
            endpoint: endpoint, passphrase: passphrase,
            url: pending.url, fileName: pending.fileName, destDir: destDir)
        sending = false
        switch result {
        case .success(let queueId):
            logStore.add(entry: QueueLogEntry(
                queueId: queueId, fileName: pending.fileName,
                state: "受理", detail: "queue_id: \(queueId)", sizeBytes: sizeBytes))
            resultIsError = false
            resultMessage = "PCキューに追加しました"
        case .failure(let error):
            let message = error.displayMessage
            logStore.add(entry: QueueLogEntry(
                fileName: pending.fileName, state: "エラー", detail: message, sizeBytes: sizeBytes))
            resultIsError = true
            resultMessage = message
        }
    }
}
