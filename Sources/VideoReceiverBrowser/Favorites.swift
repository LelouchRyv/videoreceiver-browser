import SwiftUI

/// One saved page (v0.2.0). Stored on-device only (UserDefaults JSON).
struct FavoriteItem: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var url: String
    var addedAt: Date
}

/// Favorites list, persisted as JSON in UserDefaults. Duplicate URLs are
/// never added twice.
final class FavoriteStore: ObservableObject {
    @Published private(set) var items: [FavoriteItem] = []

    private let storageKey = "vr.favorites"

    init() {
        load()
    }

    func contains(url: URL) -> Bool {
        items.contains { $0.url == url.absoluteString }
    }

    func add(title: String, url: URL) {
        guard !contains(url: url) else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayTitle = trimmed.isEmpty ? (url.host ?? url.absoluteString) : trimmed
        items.insert(
            FavoriteItem(id: UUID(), title: displayTitle,
                         url: url.absoluteString, addedAt: Date()),
            at: 0)
        save()
    }

    func remove(url: URL) {
        items.removeAll { $0.url == url.absoluteString }
        save()
    }

    func remove(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([FavoriteItem].self, from: data)
        else { return }
        items = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

/// Favorites list sheet. Tapping a row opens it in the browser and closes
/// the sheet; swipe deletes.
struct FavoritesView: View {
    @ObservedObject var store: FavoriteStore
    var onSelect: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if store.items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "star")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("お気に入りはまだありません")
                            .foregroundStyle(.secondary)
                        Text("ページを開いて下の星ボタンで追加できます")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(store.items) { item in
                            Button {
                                if let url = URL(string: item.url) {
                                    onSelect(url)
                                }
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                    Text(item.url)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .onDelete { offsets in
                            store.remove(at: offsets)
                        }
                    }
                }
            }
            .navigationTitle("お気に入り")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完了") { dismiss() }
                }
            }
        }
    }
}
