import Foundation
import Testing

@testable import Vistalk

struct ScenarioAgentTests {
    @Test func schemaEnforcesRequestedCount() throws {
        let schema = try JSONSerialization.jsonObject(
            with: Data(ScenarioAgent.schemaJSON(count: 3).utf8)) as? [String: Any]
        let scenarios = try #require(
            (schema?["properties"] as? [String: Any])?["scenarios"] as? [String: Any])
        #expect(scenarios["minItems"] as? Int == 3)
        #expect(scenarios["maxItems"] as? Int == 3)
    }

    @Test func generateDecodesDrafts() async throws {
        let json = """
            {"scenarios": [{
              "title": "Emergency Room Entrance",
              "intro": "You just arrived at the hospital.",
              "difficulty": "intermediate",
              "image_query": "hospital emergency entrance",
              "key_facts": ["f1", "f2", "f3", "f4", "f5"],
              "hints": ["h1", "h2", "h3"],
              "reference_answers": ["Simple.", "Fluent."]
            }]}
            """
        let agent = ScenarioAgent(
            client: MockLLMClient(chatResponse: json, embeddings: []))
        let drafts = try await agent.generate(topic: "hospital", count: 1)
        #expect(drafts.count == 1)
        #expect(drafts[0].imageQuery == "hospital emergency entrance")
    }
}

struct SlugifyTests {
    @Test func matchesPipelineBehavior() {
        #expect(slugify("Coffee Shop") == "coffee-shop")
        #expect(slugify("Morning rush, at the counter!") == "morning-rush-at-the-counter")
        #expect(slugify("Café à Paris") == "cafe-a-paris")
        #expect(slugify("--hello--") == "hello")
    }
}

struct OpenverseClientTests {
    @Test func relaxesOverSpecificQueries() {
        let candidates = OpenverseClient.queryCandidates(
            imageQuery: "supermarket discount area, price tags showing '50% OFF', man pointing",
            topic: "supermarket")
        #expect(candidates[0] == "supermarket discount area price tags showing")
        #expect(candidates.last == "supermarket")
        #expect(Set(candidates).count == candidates.count)  // deduped
    }

    @Test func avoidsRedundantTopicPrefix() {
        #expect(OpenverseClient.queryCandidates(imageQuery: "park", topic: "park") == ["park"])
    }

    @Test func rejectsHTMLAndTinyFiles() {
        #expect(!OpenverseClient.looksLikeImage(Data("<html>err</html>".utf8)))
        var tiny = Data([0xFF, 0xD8])
        tiny.append(Data(repeating: 0, count: 100))
        #expect(!OpenverseClient.looksLikeImage(tiny))
        var jpeg = Data([0xFF, 0xD8])
        jpeg.append(Data(repeating: 0, count: 20_000))
        #expect(OpenverseClient.looksLikeImage(jpeg))
    }
}
