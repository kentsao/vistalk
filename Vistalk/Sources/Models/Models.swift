import Foundation
import SwiftData

@Model
final class TopicGroup {
    @Attribute(.unique) var topicID: String
    var name: String
    @Relationship(deleteRule: .cascade, inverse: \Scenario.topic)
    var scenarios: [Scenario] = []

    init(topicID: String, name: String) {
        self.topicID = topicID
        self.name = name
    }

    /// Fraction of scenarios with at least one attempt, for the progress ring.
    var progress: Double {
        guard !scenarios.isEmpty else { return 0 }
        let practiced = scenarios.filter { !$0.attempts.isEmpty }.count
        return Double(practiced) / Double(scenarios.count)
    }
}

@Model
final class Scenario {
    @Attribute(.unique) var scenarioID: String
    var title: String
    var intro: String
    var difficulty: String  // beginner | intermediate | advanced
    var imageFile: String
    var imageCredit: String
    var imageLicense: String
    var keyFacts: [String]
    var hints: [String]
    var referenceAnswers: [String]
    /// "seed" = bundled pack image; "user" = photo in UserPhotoStore.
    var origin: String = "seed"
    /// Learner-supplied background info about the picture; treated as ground
    /// truth by the vision and assessment agents (fixes wrong model facts).
    var userContext: String = ""
    /// Spaced review (gentle forgetting-curve schedule, see ReviewScheduler).
    var reviewIntervalDays: Int = 0
    var nextReviewAt: Date?
    var topic: TopicGroup?
    @Relationship(deleteRule: .cascade, inverse: \Attempt.scenario)
    var attempts: [Attempt] = []

    init(
        scenarioID: String, title: String, intro: String, difficulty: String,
        imageFile: String, imageCredit: String, imageLicense: String,
        keyFacts: [String], hints: [String], referenceAnswers: [String],
        origin: String = "seed"
    ) {
        self.scenarioID = scenarioID
        self.title = title
        self.intro = intro
        self.difficulty = difficulty
        self.imageFile = imageFile
        self.imageCredit = imageCredit
        self.imageLicense = imageLicense
        self.keyFacts = keyFacts
        self.hints = hints
        self.referenceAnswers = referenceAnswers
        self.origin = origin
    }

    var bestScore: Int? { attempts.map(\.overallScore).max() }

    var isDueForReview: Bool {
        guard let nextReviewAt else { return false }
        return nextReviewAt <= .now
    }

    var imageURL: URL? {
        if origin == "user" {
            return UserPhotoStore.url(for: imageFile)
        }
        return Bundle.main.url(
            forResource: imageFile, withExtension: nil,
            subdirectory: "SeedPack/images"
        )
    }
}

@Model
final class Attempt {
    var date: Date
    var userText: String
    var inputMode: String  // text | voice
    var contentScore: Int
    var grammarScore: Int
    var vocabularyScore: Int
    var nativeRewrite: String
    var scenario: Scenario?

    init(
        date: Date = .now, userText: String, inputMode: String,
        contentScore: Int, grammarScore: Int, vocabularyScore: Int,
        nativeRewrite: String
    ) {
        self.date = date
        self.userText = userText
        self.inputMode = inputMode
        self.contentScore = contentScore
        self.grammarScore = grammarScore
        self.vocabularyScore = vocabularyScore
        self.nativeRewrite = nativeRewrite
    }

    /// Derived client-side: the local model's holistic score is poorly
    /// calibrated (see tools/vistalk_common.py), so we weight sub-scores.
    var overallScore: Int {
        Int((Double(contentScore) * 0.45 + Double(grammarScore) * 0.35
            + Double(vocabularyScore) * 0.2).rounded())
    }
}
