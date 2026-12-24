import Foundation

/// Keeps one bearer token for the local YouTube Music API server and makes sure only one
/// authorisation request is in flight, however many callers ask at once.
actor YouTubeMusicAuthenticator {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    /// Name this app announces to the API server.
    static let clientID = "dynamac"

    private let baseURL: URL
    private let transport: Transport
    private var token: String?
    private var inFlight: Task<String?, Never>?

    init(baseURL: URL, transport: @escaping Transport) {
        self.baseURL = baseURL
        self.transport = transport
    }

    func currentToken() async -> String? {
        if let token { return token }
        if let inFlight { return await inFlight.value }
        let task = Task { await requestToken() }
        inFlight = task
        let result = await task.value
        token = result
        inFlight = nil
        return result
    }

    /// Call after a 401 or 403; the next request asks for a fresh token.
    func invalidate() { token = nil }

    private func requestToken() async -> String? {
        var request = URLRequest(url: baseURL.appending(path: "auth/\(Self.clientID)"))
        request.httpMethod = "POST"
        guard let (data, response) = try? await transport(request), (200...299).contains(response.statusCode),
              let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let value = body["accessToken"] as? String, !value.isEmpty
        else { return nil }
        return value
    }
}
