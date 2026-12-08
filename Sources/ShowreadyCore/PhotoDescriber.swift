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
        let (text, model) = try await ask(Self.instructions(kind: kind), jpeg: jpeg, preferred: preferred)
        return (try Self.parse(text: text), model)
    }

    /// What a staged photo's added furniture is and where it sits, anchored
    /// to the room's permanent features, so other angles of the same room
    /// can be staged with the same pieces in the same places.
    public static let stagingPlanInstructions = """
    This photo shows a virtually staged room. Write a staging plan that lets someone place exactly the same furniture into a different photo of this same room, taken from another angle. Reply with JSON only: {"plan": "..."}.
    In the plan, list every piece of added furniture, rug, lamp, bedding, plant and decor item. For each: what it is, its size and shape, color, material and any details that identify it. Then where it sits, anchored to the room's permanent features: which wall (by what is on it: windows, doors, closet, fireplace, outlets, vents), how far from a corner or opening, what it faces, and what it is next to. Never say left or right of the photo; the next photo is taken from a different spot.
    Start the plan with one sentence naming the room's permanent features you used as anchors (for example "Room with two windows on one wall, a closet with sliding doors opposite, an entry door in the corner beside the closet") so they can be found from another angle.
    Describe only things that were added. Ignore the floor, walls, windows, doors, fixtures and anything built in. Plain sentences, under 1500 characters.
    """

    /// Returns the staging plan and the model that wrote it.
    public func stagingPlan(jpeg: Data, preferred: String?) async throws -> (String, String) {
        let (text, model) = try await ask(Self.stagingPlanInstructions, jpeg: jpeg, preferred: preferred, detail: "high")
        return (try Self.parsePlan(text: text), model)
    }

    /// Sends one instruction and one photo; tries the next model if OpenAI has
    /// retired one. Returns the reply text and the model that answered.
    private func ask(_ instructions: String, jpeg: Data, preferred: String?, detail: String = "low") async throws -> (String, String) {
        guard !apiKey.isEmpty else { throw OpenAIError.missingKey }
        var order = Self.models
        if let p = preferred, let i = order.firstIndex(of: p) { order.remove(at: i); order.insert(p, at: 0) }
        var lastError: Error = OpenAIError.badResponse("no model answered")
        for model in order {
            do {
                return (try await call(model: model, jpeg: jpeg, instructions: instructions, detail: detail), model)
            } catch let e as OpenAIError where e.isModelGone {
                lastError = e
                continue
            }
        }
        throw lastError
    }

    private func call(model: String, jpeg: Data, instructions: String, detail: String) async throws -> String {
        var req = URLRequest(url: baseURL.appendingPathComponent("chat/completions"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 90
        let body: [String: Any] = [
            "model": model,
            "response_format": ["type": "json_object"],
            "max_completion_tokens": 3000,
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "text", "text": instructions],
                    ["type": "image_url", "image_url": [
                        "url": "data:image/jpeg;base64,\(jpeg.base64EncodedString())",
                        "detail": detail,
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
        return try Self.replyText(data)
    }

    /// The text of a chat completion's first choice.
    static func replyText(_ data: Data) throws -> String {
        struct Completion: Decodable {
            struct Choice: Decodable { struct Message: Decodable { var content: String? }; var message: Message }
            var choices: [Choice]
        }
        guard let text = try JSONDecoder().decode(Completion.self, from: data).choices.first?.message.content
        else { throw OpenAIError.badResponse("empty reply") }
        return text
    }

    /// The JSON object inside a reply, tolerating text around it.
    static func jsonObject(_ text: String) throws -> Data {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}")
        else { throw OpenAIError.badResponse("no JSON in reply") }
        return Data(text[start...end].utf8)
    }

    public static func parsePlan(text: String) throws -> String {
        struct Plan: Decodable { var plan: String }
        let plan = try JSONDecoder().decode(Plan.self, from: jsonObject(text)).plan
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plan.isEmpty else { throw OpenAIError.badResponse("empty staging plan") }
        return plan
    }

    /// Pulls the JSON the model wrote out of a chat completion.
    public static func parse(_ data: Data) throws -> PhotoInfo {
        try parse(text: replyText(data))
    }

    public static func parse(text: String) throws -> PhotoInfo {
        let info = try JSONDecoder().decode(PhotoInfo.self, from: jsonObject(text))
        let title = info.title.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !title.isEmpty else { throw OpenAIError.badResponse("empty title") }
        return PhotoInfo(title: title, description: info.description.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
