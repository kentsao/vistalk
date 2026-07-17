import Foundation

/// One grammar/word-choice fix in the learner's text.
struct Correction: Codable, Hashable, Sendable {
    let original: String
    let corrected: String
    let explanation: String
}

/// Mirrors ASSESSMENT_SCHEMA in tools/vistalk_common.py (snake_case JSON).
struct AssessmentResult: Codable, Equatable, Sendable {
    let contentScore: Int
    let grammarScore: Int
    let vocabularyScore: Int
    let overallScore: Int
    let coveredFacts: [String]
    let missedFacts: [String]
    let corrections: [Correction]
    let nativeRewrite: String
    let encouragement: String

    /// The local model's holistic score is poorly calibrated (bench finding):
    /// derive the number we show from the sub-scores instead.
    var derivedOverall: Int {
        Int((Double(contentScore) * 0.45 + Double(grammarScore) * 0.35
            + Double(vocabularyScore) * 0.2).rounded())
    }
}

/// Scores a learner's description against the scenario's key facts.
/// The prompts here MIRROR tools/vistalk_common.py — keep them in sync.
struct AssessmentAgent: Sendable {
    let client: LLMClient

    static let systemPrompt = """
        You are an encouraging English tutor inside a picture-description learning app.
        The learner was shown a picture and asked to describe it. You are given the
        scenario's KEY FACTS (the ground truth of what the picture shows) and the
        learner's description.

        Assess the description:
        1. content_score (0-100): how many key facts the description covers, weighted by
           importance. Mentioning things plausibly in such a scene but not listed is fine
           and must NOT be penalized.
        2. grammar_score (0-100): grammatical correctness of what they wrote.
        3. vocabulary_score (0-100): word choice, variety, and naturalness.
        4. overall_score (0-100): holistic, not a strict average.
        5. covered_facts / missed_facts: which key facts were and were not mentioned.
        6. corrections: each grammar or word-choice error with the original fragment, the
           fix, and a one-sentence explanation a learner can understand.
        7. native_rewrite: the learner's own description rewritten the way a fluent
           native speaker would naturally say it. Keep their ideas; do not add facts
           they did not mention.
        8. encouragement: one short, specific, positive sentence about what they did well.

        Be fair to beginners: short simple correct sentences deserve good grammar scores.
        """

    static let schemaJSON = """
        {
          "type": "object",
          "properties": {
            "content_score": {"type": "integer"},
            "grammar_score": {"type": "integer"},
            "vocabulary_score": {"type": "integer"},
            "overall_score": {"type": "integer"},
            "covered_facts": {"type": "array", "items": {"type": "string"}},
            "missed_facts": {"type": "array", "items": {"type": "string"}},
            "corrections": {
              "type": "array",
              "items": {
                "type": "object",
                "properties": {
                  "original": {"type": "string"},
                  "corrected": {"type": "string"},
                  "explanation": {"type": "string"}
                },
                "required": ["original", "corrected", "explanation"]
              }
            },
            "native_rewrite": {"type": "string"},
            "encouragement": {"type": "string"}
          },
          "required": [
            "content_score", "grammar_score", "vocabulary_score", "overall_score",
            "covered_facts", "missed_facts", "corrections", "native_rewrite",
            "encouragement"
          ]
        }
        """

    static func userMessage(
        keyFacts: [String], intro: String, userText: String, userContext: String = ""
    ) -> String {
        let context = userContext.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextBlock = context.isEmpty
            ? ""
            : "BACKGROUND INFO FROM THE LEARNER (they know this picture — treat "
                + "as additional ground truth):\n\(context)\n"
        return "SCENARIO INTRO: \(intro)\n"
            + contextBlock
            + "KEY FACTS OF THE PICTURE:\n"
            + keyFacts.map { "- \($0)" }.joined(separator: "\n")
            + "\n\nLEARNER'S DESCRIPTION:\n\(userText)"
    }

    func assess(
        keyFacts: [String], intro: String, userText: String, userContext: String = ""
    ) async throws -> AssessmentResult {
        let messages = [
            ChatMessage(role: "system", content: Self.systemPrompt),
            ChatMessage(
                role: "user",
                content: Self.userMessage(
                    keyFacts: keyFacts, intro: intro, userText: userText,
                    userContext: userContext)),
        ]
        let data = try await client.chatJSON(
            messages: messages, schemaJSON: Self.schemaJSON)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(AssessmentResult.self, from: data)
    }
}

/// Instant similarity pre-score against the scenario's reference answers,
/// shown while the full assessment is still generating.
struct EmbeddingScorer: Sendable {
    let client: LLMClient

    /// Best cosine similarity between the learner's text and any reference,
    /// as a 0...1 value.
    func similarity(userText: String, referenceAnswers: [String]) async throws -> Double {
        guard !referenceAnswers.isEmpty else { return 0 }
        let vectors = try await client.embed(texts: [userText] + referenceAnswers)
        guard let user = vectors.first, vectors.count == referenceAnswers.count + 1
        else { return 0 }
        return vectors.dropFirst().map { cosineSimilarity(user, $0) }.max() ?? 0
    }
}
