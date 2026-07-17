import Foundation

/// One chat turn sent to the local model.
struct ChatMessage: Codable, Sendable {
    let role: String
    let content: String
}

/// Abstraction over local model backends: OllamaClient today (Mac/LAN),
/// FoundationModelsClient later (on-device Apple Intelligence, milestone 6).
protocol LLMClient: Sendable {
    /// Structured-output chat: returns the raw JSON produced under `schemaJSON`.
    /// `imagesB64` attaches base64 JPEGs to the last message (vision models).
    func chatJSON(messages: [ChatMessage], schemaJSON: String, imagesB64: [String]?)
        async throws -> Data
    func embed(texts: [String]) async throws -> [[Double]]
}

extension LLMClient {
    func chatJSON(messages: [ChatMessage], schemaJSON: String) async throws -> Data {
        try await chatJSON(messages: messages, schemaJSON: schemaJSON, imagesB64: nil)
    }
}

enum LLMError: LocalizedError {
    case badURL
    case http(Int)
    case emptyStructuredOutput
    case notDecodable

    var errorDescription: String? {
        switch self {
        case .badURL: "The Ollama server URL in Settings is not a valid URL."
        case .http(let code): "The model server answered HTTP \(code)."
        case .emptyStructuredOutput:
            "The model returned no structured output after several tries."
        case .notDecodable: "The model server sent a response the app couldn't read."
        }
    }
}

/// App-level model configuration, shared by Settings UI and client factory.
enum ModelConfig {
    static let defaultBaseURL = "http://localhost:11434"
    // Bench (2026-07, M1 16GB): 4b-instruct ≈ 25s/assessment with judging
    // comparable to the thinking variants; 8b = optional quality tier.
    static let defaultChatModel = "qwen3-vl:4b-instruct"
    static let defaultEmbedModel = "nomic-embed-text"

    static let baseURLKey = "ollamaBaseURL"
    static let chatModelKey = "ollamaChatModel"
    /// "ollama" (server) | "appleIntelligence" (on-device, iOS 26/macOS 26+)
    static let engineKey = "assessmentEngine"

    static var useOnDeviceEngine: Bool {
        UserDefaults.standard.string(forKey: engineKey) == "appleIntelligence"
    }

    static func makeClient() -> OllamaClient {
        let defaults = UserDefaults.standard
        let raw = defaults.string(forKey: baseURLKey) ?? defaultBaseURL
        let model = defaults.string(forKey: chatModelKey) ?? defaultChatModel
        return OllamaClient(
            baseURL: URL(string: raw) ?? URL(string: defaultBaseURL)!,
            chatModel: model
        )
    }
}

/// Talks to Ollama's HTTP API (localhost on the Mac; the Mac's LAN address
/// from an iPhone at home). Mirrors tools/vistalk_common.py `chat_json`,
/// including the empty-structured-output retry.
final class OllamaClient: LLMClient {
    let baseURL: URL
    let chatModel: String
    let embedModel: String
    private let session: URLSession

    init(
        baseURL: URL,
        chatModel: String = ModelConfig.defaultChatModel,
        embedModel: String = ModelConfig.defaultEmbedModel
    ) {
        self.baseURL = baseURL
        self.chatModel = chatModel
        self.embedModel = embedModel
        let config = URLSessionConfiguration.ephemeral  // no caches on disk
        config.timeoutIntervalForRequest = 300  // local models are slow, not dead
        self.session = URLSession(configuration: config)
    }

    func chatJSON(
        messages: [ChatMessage], schemaJSON: String, imagesB64: [String]?
    ) async throws -> Data {
        let schema = try JSONSerialization.jsonObject(with: Data(schemaJSON.utf8))
        var msgs = messages.map { ["role": $0.role, "content": $0.content] as [String: Any] }
        if let imagesB64, !imagesB64.isEmpty, !msgs.isEmpty {
            msgs[msgs.count - 1]["images"] = imagesB64
        }
        let body: [String: Any] = [
            "model": chatModel,
            "messages": msgs,
            "stream": false,
            "format": schema,
            "options": ["temperature": 0.2],
        ]
        let payload = try JSONSerialization.data(withJSONObject: body)

        // Thinking-capable models occasionally return an empty structured
        // response; retry a couple of times (same policy as the pipeline).
        for _ in 0..<3 {
            let data = try await post(path: "/api/chat", payload: payload)
            struct ChatResponse: Decodable {
                struct Message: Decodable { let content: String }
                let message: Message
            }
            guard let response = try? JSONDecoder().decode(ChatResponse.self, from: data)
            else { throw LLMError.notDecodable }
            if !response.message.content.isEmpty {
                return Data(response.message.content.utf8)
            }
        }
        throw LLMError.emptyStructuredOutput
    }

    func embed(texts: [String]) async throws -> [[Double]] {
        let body: [String: Any] = ["model": embedModel, "input": texts]
        let payload = try JSONSerialization.data(withJSONObject: body)
        let data = try await post(path: "/api/embed", payload: payload)
        struct EmbedResponse: Decodable { let embeddings: [[Double]] }
        guard let response = try? JSONDecoder().decode(EmbedResponse.self, from: data)
        else { throw LLMError.notDecodable }
        return response.embeddings
    }

    /// Cheap reachability probe for the Settings screen.
    func ping() async -> Bool {
        guard let url = URL(string: "/api/tags", relativeTo: baseURL) else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 3
        guard let (_, response) = try? await session.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    private func post(path: String, payload: Data) async throws -> Data {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw LLMError.badURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = payload
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw LLMError.http(http.statusCode)
        }
        return data
    }
}

func cosineSimilarity(_ a: [Double], _ b: [Double]) -> Double {
    guard !a.isEmpty, a.count == b.count else { return 0 }
    var dot = 0.0, na = 0.0, nb = 0.0
    for (x, y) in zip(a, b) {
        dot += x * y
        na += x * x
        nb += y * y
    }
    guard na > 0, nb > 0 else { return 0 }
    return dot / ((na * nb).squareRoot())
}
