import Foundation
import Testing

@testable import Vistalk

/// End-to-end tests against a REAL local Ollama. Skipped unless the env var
/// is set (CI has no model server):
///   TEST_RUNNER_VISTALK_LIVE_TESTS=1 xcodebuild ... test
/// Running inside the app host also proves the App Sandbox's network-client
/// entitlement covers the Ollama call path.
struct LiveOllamaTests {
    static let isLive = ProcessInfo.processInfo.environment["VISTALK_LIVE_TESTS"] == "1"

    @Test(.enabled(if: isLive)) func assessesFlawedBeginnerText() async throws {
        let client = OllamaClient(baseURL: URL(string: ModelConfig.defaultBaseURL)!)
        let agent = AssessmentAgent(client: client)
        let result = try await agent.assess(
            keyFacts: [
                "A barista is steaming milk behind the counter",
                "There is a long line of customers waiting to order",
                "A glass display case shows pastries and muffins",
            ],
            intro: "You just walked into a busy coffee shop in the morning.",
            userText: "There is many peoples waiting for coffee. A man make the milk hot."
        )
        // Grammar is broken: the judge must notice and must correct something.
        #expect(result.grammarScore < 80)
        #expect(!result.corrections.isEmpty)
        #expect(!result.nativeRewrite.isEmpty)
        // Two of three facts are mentioned: content must not be zero.
        #expect(result.contentScore > 0)
    }

    @Test(.enabled(if: isLive)) func embeddingPreScoreRanksRelevanceCorrectly() async throws {
        let client = OllamaClient(baseURL: URL(string: ModelConfig.defaultBaseURL)!)
        let scorer = EmbeddingScorer(client: client)
        let references = [
            "A barista is steaming milk while a long line of customers waits."
        ]
        let onTopic = try await scorer.similarity(
            userText: "A man is making coffee and people are waiting in line.",
            referenceAnswers: references)
        let offTopic = try await scorer.similarity(
            userText: "My favorite planet is Jupiter because it is very large.",
            referenceAnswers: references)
        #expect(onTopic > offTopic)
        #expect(onTopic > 0.5)
    }
}
