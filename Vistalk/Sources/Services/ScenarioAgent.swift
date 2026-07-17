import Foundation

/// A text-only scenario draft for a brand-new topic, including the stock-photo
/// search query. Mirrors tools/gen_scenarios.py (snake_case JSON).
struct TopicScenarioDraft: Codable, Equatable, Sendable {
    let title: String
    let intro: String
    let difficulty: String
    let imageQuery: String
    let keyFacts: [String]
    let hints: [String]
    let referenceAnswers: [String]
}

/// Generates practice scenarios for any topic the learner types — the in-app
/// twin of the content pipeline's gen_scenarios.py. Keep prompts in sync.
struct ScenarioAgent: Sendable {
    let client: LLMClient

    static let systemPrompt = """
        You create practice scenarios for a picture-description English learning app.
        For the given topic group, invent distinct, concrete scenes a learner could be
        shown as a photo. Spread difficulties (beginner, intermediate, advanced).

        For each scenario provide:
        - title: short and specific (e.g. "Morning rush at the counter").
        - intro: 1-2 sentences that set the scene for the learner, second person,
          e.g. "You just walked into a busy coffee shop...". Do NOT describe the
          picture's details in the intro — the learner must do that themselves.
        - difficulty: beginner | intermediate | advanced.
        - image_query: 3-6 English keywords to find a matching stock photo.
        - key_facts: 5-8 short factual statements about what the picture shows
          (objects, people, actions, atmosphere). These are the ground truth used to
          score the learner, so keep them concrete and visible in a typical such photo.
        - hints: 3 short hints (useful vocabulary or a sentence starter), ordered from
          gentle nudge to bigger help.
        - reference_answers: 2-3 example descriptions of the picture at different
          levels: one simple (A2), one fluent native-like (C1). Each 2-5 sentences,
          covering most key facts.
        """

    static func schemaJSON(count: Int) -> String {
        """
        {
          "type": "object",
          "properties": {
            "scenarios": {
              "type": "array",
              "minItems": \(count),
              "maxItems": \(count),
              "items": {
                "type": "object",
                "properties": {
                  "title": {"type": "string"},
                  "intro": {"type": "string"},
                  "difficulty": {"type": "string", "enum": ["beginner", "intermediate", "advanced"]},
                  "image_query": {"type": "string"},
                  "key_facts": {"type": "array", "items": {"type": "string"}, "minItems": 5, "maxItems": 8},
                  "hints": {"type": "array", "items": {"type": "string"}, "minItems": 3, "maxItems": 3},
                  "reference_answers": {"type": "array", "items": {"type": "string"}, "minItems": 2, "maxItems": 3}
                },
                "required": ["title", "intro", "difficulty", "image_query", "key_facts", "hints", "reference_answers"]
              }
            }
          },
          "required": ["scenarios"]
        }
        """
    }

    func generate(topic: String, count: Int) async throws -> [TopicScenarioDraft] {
        struct Wrapper: Codable { let scenarios: [TopicScenarioDraft] }
        let messages = [
            ChatMessage(role: "system", content: Self.systemPrompt),
            ChatMessage(
                role: "user",
                content: "Topic group: \(topic)\nNumber of scenarios: \(count)"),
        ]
        let data = try await client.chatJSON(
            messages: messages, schemaJSON: Self.schemaJSON(count: count))
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return Array(try decoder.decode(Wrapper.self, from: data).scenarios.prefix(count))
    }
}

/// Slug helper matching tools/vistalk_common.py slugify (ASCII-only kebab).
func slugify(_ text: String) -> String {
    let folded = text.folding(options: .diacriticInsensitive, locale: .init(identifier: "en_US"))
    var out = ""
    var lastWasDash = true  // suppress leading dash
    for scalar in folded.lowercased().unicodeScalars {
        if ("a"..."z").contains(String(scalar)) || ("0"..."9").contains(String(scalar)) {
            out.append(Character(scalar))
            lastWasDash = false
        } else if !lastWasDash {
            out.append("-")
            lastWasDash = true
        }
    }
    while out.hasSuffix("-") { out.removeLast() }
    return out
}
