import Foundation

/// A listing-style title and caption for one photo.
public struct PhotoInfo: Codable, Equatable, Sendable {
    public var title: String
    public var description: String
    public init(title: String, description: String) {
        self.title = title; self.description = description
    }
}

/// Names and describes a listing photo with a small vision model. Costs a
/// fraction of a cent: the photo goes up small, at low detail.
public struct PhotoDescriber: Sendable {
    /// Tried in order; the first one OpenAI still offers wins. The caller
    /// remembers the winner and passes it first next time.
    public static let models = ["gpt-5-mini", "gpt-4.1-mini", "gpt-4o-mini"]

    public let apiKey: String
    public var baseURL = URL(string: "https://api.openai.com/v1")!
    private let session: URLSession

    public init(apiKey: String, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.session = session
    }

    public static func instructions(kind: PhotoKind) -> String {
        """
        You write captions for real estate listing photos. Look at this \(kind == .interior ? "interior" : "exterior") photo and reply with JSON only: {"title": "...", "description": "..."}.
        title: 1 to 4 words naming the room or view, in title case, like "Kitchen", "Primary Bedroom", "Basement Family Room", "Laundry Room", "Front Exterior", "Backyard Patio". No punctuation.
        description: one or two plain sentences, under 200 characters, about what is permanently there and visible: the room's features, finishes, flooring, windows, light, built-ins, and for exteriors the house, yard and landscaping.
        Rules: describe only what you can see. Ignore furniture, decor and personal items. No guesses about size, age, brands or the neighborhood. Never mention people, families, or who the home would suit. No hype words like stunning, amazing or dream.
        """
    }

    /// Returns the info and the model that produced it.
    public func describe(jpeg: Data, kind: PhotoKind, preferred: String?) async throws -> (PhotoInfo, String) {
        guard !apiKey.isEmpty else { throw OpenAIError.missingKey }
        var order = Self.models
        if let p = preferred, let i = order.firstIndex(of: p) { order.remove(at: i); order.insert(p, at: 0) }
        var lastError: Error = OpenAIError.badResponse("no model answered")
        for model in order {
            do {
                return (try await call(model: model, jpeg: jpeg, kind: kind), model)
            } catch let e as OpenAIError where e.isModelGone {
                lastError = e
                continue
            }
        }
        throw lastError
    }

    private func call(model: String, jpeg: Data, kind: PhotoKind) async throws -> PhotoInfo {
        var req = URLRequest(url: baseURL.appendingPathComponent("chat/completions"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 60
        let body: [String: Any] = [
            "model": model,
            "response_format": ["type": "json_object"],
            "max_completion_tokens": 1200,
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "text", "text": Self.instructions(kind: kind)],
                    ["type": "image_url", "image_url": [
                        "url": "data:image/jpeg;base64,\(jpeg.base64EncodedString())",
                        "detail": "low",
                    ]],
                ],
            ]],
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let msg = (try? JSONDecoder().decode(OpenAIImageClient.ErrorEnvelope.self, from: data))?.error?.message ?? ""
            throw OpenAIError.http(status: status, message: msg)
        }
        return try Self.parse(data)
    }

    /// Pulls the JSON the model wrote out of a chat completion.
    public static func parse(_ data: Data) throws -> PhotoInfo {
        struct Completion: Decodable {
            struct Choice: Decodable { struct Message: Decodable { var content: String? }; var message: Message }
            var choices: [Choice]
        }
        guard let text = try JSONDecoder().decode(Completion.self, from: data).choices.first?.message.content,
              let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}")
        else { throw OpenAIError.badResponse("no caption in reply") }
        let info = try JSONDecoder().decode(PhotoInfo.self, from: Data(text[start...end].utf8))
        let title = info.title.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !title.isEmpty else { throw OpenAIError.badResponse("empty title") }
        return PhotoInfo(title: title, description: info.description.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
