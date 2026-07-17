import Foundation
import ImageIO
import Testing

@testable import Vistalk

private let sampleDraftJSON = """
    {
      "title": "Morning Market Stall",
      "intro": "You just stopped at a fruit stall on your way to work.",
      "difficulty": "intermediate",
      "key_facts": ["f1", "f2", "f3", "f4", "f5"],
      "hints": ["h1", "h2", "h3"],
      "reference_answers": ["Simple answer.", "Fluent answer."]
    }
    """

struct VisionAgentTests {
    /// A real image from the bundled seed pack — tests run in the app host.
    private func bundledImageData() throws -> Data {
        let pack = try SeedPackImporter.loadBundledPack()
        let file = try #require(pack.topics.first?.scenarios.first?.image.file)
        let url = try #require(
            Bundle.main.url(
                forResource: file, withExtension: nil, subdirectory: "SeedPack/images"))
        return try Data(contentsOf: url)
    }

    @Test func draftDecodesFromSnakeCase() async throws {
        let agent = VisionAgent(
            client: MockLLMClient(chatResponse: sampleDraftJSON, embeddings: []))
        let draft = try await agent.makeDraft(fromImageData: bundledImageData())
        #expect(draft.title == "Morning Market Stall")
        #expect(draft.keyFacts.count == 5)
        #expect(draft.referenceAnswers.count == 2)
    }

    @Test func downscalerCapsLongSide() throws {
        let data = try bundledImageData()
        let jpeg = try ImageDownscaler.jpegData(from: data)
        let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(max(image.width, image.height) <= ImageDownscaler.maxSide)
        // and it is actually a JPEG
        #expect(jpeg.starts(with: [0xFF, 0xD8]))
    }

    @Test func downscalerRejectsNonImages() {
        #expect(throws: ImageDownscaler.DownscaleError.self) {
            try ImageDownscaler.jpegData(from: Data("not an image".utf8))
        }
    }
}

/// Live E2E — real qwen3-vl vision over a real seed image. Env-gated like
/// the other live tests (TEST_RUNNER_VISTALK_LIVE_TESTS=1).
struct LiveVisionTests {
    @Test(.enabled(if: LiveOllamaTests.isLive)) func visionBuildsScenarioFromPhoto()
        async throws
    {
        let pack = try SeedPackImporter.loadBundledPack()
        let file = try #require(pack.topics.first?.scenarios.first?.image.file)
        let url = try #require(
            Bundle.main.url(
                forResource: file, withExtension: nil, subdirectory: "SeedPack/images"))
        let agent = VisionAgent(
            client: OllamaClient(baseURL: URL(string: ModelConfig.defaultBaseURL)!))
        let draft = try await agent.makeDraft(fromImageData: Data(contentsOf: url))
        #expect(!draft.title.isEmpty)
        #expect(draft.keyFacts.count >= 5)
        #expect(draft.hints.count == 3)
        #expect(draft.referenceAnswers.count == 2)
        #expect(["beginner", "intermediate", "advanced"].contains(draft.difficulty))
    }
}
