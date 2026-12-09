import Foundation

/// One entry in the app's on-device status log. Entries persist until the
/// user clears them manually (with confirmation); nothing auto-expires.
struct QueueLogEntry: Codable, Identifiable {
    var id: String = UUID().uuidString
    var queueId: String? = nil
    var date: Date = Date()
    var fileName: String
    var state: String
    var detail: String = ""
    var sizeBytes: Int64? = nil

    var isFinal: Bool {
        state == "完了" || state == "失敗" || state == "重複スキップ" || state == "エラー"
    }
}

final class LogStore: ObservableObject {
    @Published private(set) var entries: [QueueLogEntry] = []

    private let fileURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = base.appendingPathComponent("queue-log.json")
        load()
    }

    func add(entry: QueueLogEntry) {
        entries.insert(entry, at: 0)
        save()
    }

    func update(id: String, mutate: (inout QueueLogEntry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        mutate(&entries[index])
        save()
    }

    func clearAll() {
        entries = []
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([QueueLogEntry].self, from: data) {
            entries = decoded
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(entries) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
