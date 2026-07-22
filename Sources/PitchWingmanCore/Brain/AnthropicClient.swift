import Foundation

/// Minimal async client for the Anthropic Messages API (`POST /v1/messages`).
///
/// A plain, stateless `Sendable` struct — safe to construct fresh or share across
/// actors. No SDK dependency; this is a small wrapper over `URLSession` because the
/// package has no external dependencies configured.
public struct AnthropicClient: Sendable {

    public enum AnthropicClientError: Error, Sendable {
        /// `EnvConfig.anthropicKey` is empty — thrown before any network call is made.
        case noKey
        case http(status: Int, body: String)
        case emptyResponse
        /// The model's response text didn't contain a balanced `{...}` JSON object.
        case invalidJSON(String)
        case decode(String)
    }

    /// Model IDs used by the Brain's two-pass pipeline (cheap classify, higher-quality draft).
    public enum Model {
        public static let haiku = "claude-haiku-4-5"
        public static let sonnet = "claude-sonnet-5"
    }

    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private static let apiVersion = "2023-06-01"

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Sends a single-turn request (system prompt + one user message) and returns the
    /// concatenated text of the response's text content blocks.
    ///
    /// Throws `.noKey` immediately (no network call) if `EnvConfig.anthropicKey` is empty.
    public func complete(
        system: String,
        user: String,
        model: String,
        maxTokens: Int = 1024
    ) async throws -> String {
        let key = EnvConfig.anthropicKey
        guard !key.isEmpty else { throw AnthropicClientError.noKey }

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = RequestBody(
            model: model,
            maxTokens: maxTokens,
            system: system,
            messages: [RequestBody.Message(role: "user", content: user)]
        )
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw AnthropicClientError.emptyResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AnthropicClientError.http(status: http.statusCode, body: String(data: data, encoding: .utf8) ?? "")
        }

        let decoded = try JSONDecoder().decode(ResponseBody.self, from: data)
        let text = decoded.content.compactMap(\.text).joined()
        guard !text.isEmpty else { throw AnthropicClientError.emptyResponse }
        return text
    }

    /// Calls `complete`, then extracts the first balanced `{...}` object from the response
    /// text (models sometimes wrap JSON in prose or markdown fences despite instructions
    /// to respond with JSON only) and decodes it as `T`.
    public func completeJSON<T: Decodable>(
        _ type: T.Type,
        system: String,
        user: String,
        model: String,
        maxTokens: Int = 1024
    ) async throws -> T {
        let raw = try await complete(system: system, user: user, model: model, maxTokens: maxTokens)
        guard let jsonSlice = Self.extractJSONObject(raw) else {
            throw AnthropicClientError.invalidJSON(raw)
        }
        do {
            return try JSONDecoder().decode(T.self, from: Data(jsonSlice.utf8))
        } catch {
            throw AnthropicClientError.decode("\(error) — raw: \(jsonSlice)")
        }
    }

    /// Finds the first balanced `{...}` substring via brace counting.
    static func extractJSONObject(_ text: String) -> String? {
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0
        var index = start
        while index < text.endIndex {
            let ch = text[index]
            if ch == "{" { depth += 1 }
            if ch == "}" {
                depth -= 1
                if depth == 0 { return String(text[start...index]) }
            }
            index = text.index(after: index)
        }
        return nil
    }
}

private struct RequestBody: Encodable {
    let model: String
    let maxTokens: Int
    let system: String
    let messages: [Message]

    enum CodingKeys: String, CodingKey {
        case model, system, messages
        case maxTokens = "max_tokens"
    }

    struct Message: Encodable {
        let role: String
        let content: String
    }
}

private struct ResponseBody: Decodable {
    let content: [ContentBlock]

    struct ContentBlock: Decodable {
        let type: String
        let text: String?
    }
}
