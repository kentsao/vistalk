import Foundation
import Testing

@testable import Vistalk

/// Mock backend: canned JSON for chat, canned vectors for embed.
struct MockLLMClient: LLMClient {
    var chatResponse: String
    var embeddings: [[Double]]

    func chatJSON(
        messages: [ChatMessage], schemaJSON: String, imagesB64: [String]?
    ) async throws -> Data {
        Data(chatResponse.utf8)
    }

    func embed(texts: [String]) async throws -> [[Double]] { embeddings }
}

private let sampleResultJSON = """
    {
      "content_score": 60,
      "grammar_score": 50,
      "vocabulary_score": 65,
      "overall_score": 63,
      "covered_facts": ["A barista is steaming milk"],
      "missed_facts": ["A chalkboard menu hangs on the wall"],
      "corrections": [
        {
          "original": "There is many peoples",
          "corrected": "There are many people",
          "explanation": "Use 'are' with plural nouns; 'people' is already plural."
        }
      ],
      "native_rewrite": "There are many people waiting for coffee.",
      "encouragement": "Great job covering the main scene!"
    }
    """

struct AssessmentAgentTests {
    @Test func decodesSnakeCaseResult() async throws {
        let agent = AssessmentAgent(
            client: MockLLMClient(chatResponse: sampleResultJSON, embeddings: []))
        let result = try await agent.assess(
            keyFacts: ["A barista is steaming milk"],
            intro: "You walked into a coffee shop.",
            userText: "There is many peoples waiting for coffee.")
        #expect(result.contentScore == 60)
        #expect(result.corrections.count == 1)
        #expect(result.corrections[0].corrected == "There are many people")
        #expect(result.nativeRewrite.hasPrefix("There are"))
    }

    @Test func derivedOverallIgnoresModelHolisticScore() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let result = try decoder.decode(
            AssessmentResult.self, from: Data(sampleResultJSON.utf8))
        // 60*0.45 + 50*0.35 + 65*0.2 = 57.5 -> 58, NOT the model's 63
        #expect(result.derivedOverall == 58)
        #expect(result.derivedOverall != result.overallScore)
    }

    @Test func userMessageMirrorsPipelineFormat() {
        let message = AssessmentAgent.userMessage(
            keyFacts: ["fact one", "fact two"], intro: "The intro.",
            userText: "My answer.")
        #expect(message.contains("SCENARIO INTRO: The intro."))
        #expect(message.contains("- fact one\n- fact two"))
        #expect(message.hasSuffix("LEARNER'S DESCRIPTION:\nMy answer."))
    }

    @Test func schemaIsValidJSONAndRequiresAllFields() throws {
        let schema = try JSONSerialization.jsonObject(
            with: Data(AssessmentAgent.schemaJSON.utf8)) as? [String: Any]
        let required = try #require(schema?["required"] as? [String])
        #expect(
            Set(required).isSuperset(of: [
                "content_score", "grammar_score", "vocabulary_score",
                "corrections", "native_rewrite",
            ]))
    }
}

struct EmbeddingScorerTests {
    @Test func picksBestReferenceMatch() async throws {
        let scorer = EmbeddingScorer(
            client: MockLLMClient(
                chatResponse: "",
                embeddings: [[1, 0], [0, 1], [0.8, 0.6]]))  // user, ref1 ⟂, ref2 close
        let score = try await scorer.similarity(
            userText: "x", referenceAnswers: ["a", "b"])
        #expect(abs(score - 0.8) < 0.0001)
    }

    @Test func cosineHandlesDegenerateInput() {
        #expect(cosineSimilarity([], []) == 0)
        #expect(cosineSimilarity([1, 2], [1, 2, 3]) == 0)
        #expect(cosineSimilarity([0, 0], [1, 1]) == 0)
    }
}
