import Foundation
import SwiftData
import Testing

@testable import Vistalk

@MainActor
struct SeedPackTests {
    private func freshContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: TopicGroup.self, Scenario.self, Attempt.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    @Test func bundledPackDecodes() throws {
        let pack = try SeedPackImporter.loadBundledPack()
        #expect(pack.formatVersion == 1)
        #expect(pack.language == "en")
        #expect(pack.topics.count == 5)
        #expect(pack.topics.flatMap(\.scenarios).count == 20)
    }

    @Test func everyScenarioIsComplete() throws {
        let pack = try SeedPackImporter.loadBundledPack()
        for scenario in pack.topics.flatMap(\.scenarios) {
            #expect(scenario.keyFacts.count >= 5, "\(scenario.id) lacks key facts")
            #expect(scenario.hints.count == 3, "\(scenario.id) lacks hints")
            #expect(scenario.referenceAnswers.count >= 2, "\(scenario.id) lacks references")
            #expect(!scenario.image.file.isEmpty, "\(scenario.id) lacks an image")
        }
    }

    @Test func everyScenarioImageIsBundled() throws {
        let pack = try SeedPackImporter.loadBundledPack()
        for scenario in pack.topics.flatMap(\.scenarios) {
            let url = Bundle.main.url(
                forResource: scenario.image.file, withExtension: nil,
                subdirectory: "SeedPack/images")
            #expect(url != nil, "missing bundled image \(scenario.image.file)")
        }
    }

    @Test func importIsIdempotent() throws {
        let context = try freshContext()
        try SeedPackImporter.importIfNeeded(into: context)
        try SeedPackImporter.importIfNeeded(into: context)
        #expect(try context.fetchCount(FetchDescriptor<TopicGroup>()) == 5)
        #expect(try context.fetchCount(FetchDescriptor<Scenario>()) == 20)
    }

    @Test func overallScoreIsDerivedFromSubScores() {
        let attempt = Attempt(
            userText: "x", inputMode: "text",
            contentScore: 100, grammarScore: 100, vocabularyScore: 100,
            nativeRewrite: "x")
        #expect(attempt.overallScore == 100)

        let offTopic = Attempt(
            userText: "x", inputMode: "text",
            contentScore: 0, grammarScore: 95, vocabularyScore: 90,
            nativeRewrite: "x")
        // fluent-but-off-topic must not score well overall
        #expect(offTopic.overallScore < 55)
    }
}
