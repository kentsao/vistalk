import Foundation
import SwiftData

/// Decodable mirror of tools/build_pack.py output (pack.json, snake_case keys).
struct SeedPack: Decodable {
    let formatVersion: Int
    let name: String
    let language: String
    let topics: [SeedTopic]
}

struct SeedTopic: Decodable {
    let topic: String
    let topicId: String
    let scenarios: [SeedScenario]
}

struct SeedScenario: Decodable {
    let id: String
    let title: String
    let intro: String
    let difficulty: String
    let keyFacts: [String]
    let hints: [String]
    let referenceAnswers: [String]
    let image: SeedImage
}

struct SeedImage: Decodable {
    let file: String
    let credit: String
    let license: String
}

enum SeedPackError: LocalizedError {
    case packMissing

    var errorDescription: String? {
        switch self {
        case .packMissing:
            "SeedPack/pack.json is missing from the app bundle — run tools/build_pack.py and rebuild."
        }
    }
}

enum SeedPackImporter {
    static func loadBundledPack() throws -> SeedPack {
        guard
            let url = Bundle.main.url(
                forResource: "pack", withExtension: "json", subdirectory: "SeedPack")
        else { throw SeedPackError.packMissing }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(SeedPack.self, from: Data(contentsOf: url))
    }

    /// Idempotent: only imports when the store has no topics yet.
    static func importIfNeeded(into context: ModelContext) throws {
        let existing = try context.fetchCount(FetchDescriptor<TopicGroup>())
        guard existing == 0 else { return }

        let pack = try loadBundledPack()
        for seedTopic in pack.topics {
            let topic = TopicGroup(topicID: seedTopic.topicId, name: seedTopic.topic)
            context.insert(topic)
            for seed in seedTopic.scenarios {
                let scenario = Scenario(
                    scenarioID: seed.id,
                    title: seed.title,
                    intro: seed.intro,
                    difficulty: seed.difficulty,
                    imageFile: seed.image.file,
                    imageCredit: seed.image.credit,
                    imageLicense: seed.image.license,
                    keyFacts: seed.keyFacts,
                    hints: seed.hints,
                    referenceAnswers: seed.referenceAnswers
                )
                scenario.topic = topic
                context.insert(scenario)
            }
        }
        try context.save()
    }
}
