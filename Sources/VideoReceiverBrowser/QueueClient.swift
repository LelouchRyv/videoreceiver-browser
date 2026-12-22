import Foundation

/// Talks to the VideoReceiver app receiver (PC side, Tailscale-only bind).
/// The URL being queued is treated as an opaque string; this client never
/// inspects page contents.
enum QueueClientError: Error {
    case endpointNotSet
    case unreachable
    case server(Int, String)
    case badResponse

    var displayMessage: String {
        switch self {
        case .endpointNotSet:
            return "受け口のエンドポイントが未設定です（設定画面で入力してください）"
        case .unreachable:
            return "pc_unreachable（PCに届きませんでした）"
        case .server(_, let reason):
            if reason == "bad_dest_dir" {
                return "保存先が不正です（Dドライブ配下のみ）"
            }
            return reason
        case .badResponse:
            return "受け口の応答を解釈できませんでした"
        }
    }
}

struct QueueAddResponse: Decodable {
    let result: String
    let queue_id: String?
    let reason: String?
}

struct ProbeResponse: Decodable {
    let ok: Bool
    let file_name: String?
    let size_bytes: Int64?
}

struct StorageResponse: Decodable {
    let ok: Bool
    let drive: String?
    let free_bytes: Int64?
    let total_bytes: Int64?
}

struct QueueStatusResponse: Decodable {
    let status: String
    let file_name: String
    let output_size_bytes: Int64
    let dest_dir: String
}

enum QueueClient {
    private static func baseURL(endpoint: String) -> URL? {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let noSlash = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        return URL(string: noSlash)
    }

    /// Best-effort size lookup for the confirmation sheet (HEAD request).
    /// Returns nil when the server does not disclose a size.
    static func fetchSize(url: URL) async -> Int64? {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 15
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let length = response.expectedContentLength
            return length > 0 ? length : nil
        } catch {
            return nil
        }
    }

    /// POST /queue. On success returns the receiver's queue_id.
    static func addToQueue(endpoint: String, passphrase: String, url: URL, fileName: String, destDir: String) async -> Result<String, QueueClientError> {
        guard let base = baseURL(endpoint: endpoint) else { return .failure(.endpointNotSet) }
        var request = URLRequest(url: base.appendingPathComponent("queue"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !passphrase.isEmpty {
            request.setValue("Bearer \(passphrase)", forHTTPHeaderField: "Authorization")
        }
        var body: [String: String] = ["url": url.absoluteString, "file_name": fileName]
        let trimmedDest = destDir.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDest.isEmpty {
            body["dest_dir"] = trimmedDest
        }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .failure(.badResponse) }
            let decoded = try? JSONDecoder().decode(QueueAddResponse.self, from: data)
            if http.statusCode == 200, let queueId = decoded?.queue_id {
                return .success(queueId)
            }
            let reason = decoded?.reason ?? "http_\(http.statusCode)"
            return .failure(.server(http.statusCode, reason))
        } catch {
            return .failure(.unreachable)
        }
    }

    /// POST /probe: asks the PC receiver for the real file name / size.
    /// Best-effort; nil on any failure so the sheet can fall back.
    static func probe(endpoint: String, passphrase: String, url: URL, fileName: String) async -> ProbeResponse? {
        guard let base = baseURL(endpoint: endpoint) else { return nil }
        var request = URLRequest(url: base.appendingPathComponent("probe"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !passphrase.isEmpty {
            request.setValue("Bearer \(passphrase)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: String] = ["url": url.absoluteString, "file_name": fileName]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(ProbeResponse.self, from: data)
        } catch {
            return nil
        }
    }

    /// GET /storage: free / total bytes of the PC save drive.
    /// Best-effort; nil on any failure (UI just hides the line).
    static func fetchStorage(endpoint: String, passphrase: String) async -> StorageResponse? {
        guard let base = baseURL(endpoint: endpoint) else { return nil }
        var request = URLRequest(url: base.appendingPathComponent("storage"))
        request.timeoutInterval = 20
        if !passphrase.isEmpty {
            request.setValue("Bearer \(passphrase)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(StorageResponse.self, from: data)
        } catch {
            return nil
        }
    }

    /// GET /status?id=<queue_id>.
    static func fetchStatus(endpoint: String, queueId: String) async -> QueueStatusResponse? {
        guard let base = baseURL(endpoint: endpoint) else { return nil }
        var components = URLComponents(url: base.appendingPathComponent("status"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "id", value: queueId)]
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            return try JSONDecoder().decode(QueueStatusResponse.self, from: data)
        } catch {
            return nil
        }
    }
}
