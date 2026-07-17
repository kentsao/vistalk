import Foundation

#if canImport(FoundationModels)
    import FoundationModels

    /// Guided-generation mirror of AssessmentResult for Apple's on-device
    /// model (Foundation Models framework, iOS 26+/macOS 26+). Same rubric as
    /// the Ollama path — the system prompt is shared via AssessmentAgent.
    @available(iOS 26.0, macOS 26.0, *)
    @Generable
    struct GeneratedCorrection {
        @Guide(description: "The learner's original fragment containing the error")
        var original: String
        @Guide(description: "The corrected fragment")
        var corrected: String
        @Guide(description: "One-sentence explanation a learner can understand")
        var explanation: String
    }

    @available(iOS 26.0, macOS 26.0, *)
    @Generable
    struct GeneratedAssessment {
        @Guide(description: "0-100: how many key facts the description covers")
        var contentScore: Int
        @Guide(description: "0-100: grammatical correctness")
        var grammarScore: Int
        @Guide(description: "0-100: word choice, variety, naturalness")
        var vocabularyScore: Int
        @Guide(description: "0-100: holistic overall score")
        var overallScore: Int
        @Guide(description: "Key facts the learner mentioned")
        var coveredFacts: [String]
        @Guide(description: "Key facts the learner did not mention")
        var missedFacts: [String]
        @Guide(description: "Each grammar or word-choice error with its fix")
        var corrections: [GeneratedCorrection]
        @Guide(description: "The learner's description rewritten like a fluent native speaker; keep their ideas, add no new facts")
        var nativeRewrite: String
        @Guide(description: "One short, specific, positive sentence about what they did well")
        var encouragement: String
    }
#endif

enum OnDeviceError: LocalizedError {
    case unavailable(String)
    case unsupportedOS

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason): reason
        case .unsupportedOS:
            "On-device Apple Intelligence needs iOS 26 / macOS 26 or newer."
        }
    }
}

/// Availability of the system on-device model, in Settings-friendly words.
enum OnDeviceEngine {
    static func availabilityMessage() -> String? {
        #if canImport(FoundationModels)
            guard #available(iOS 26.0, macOS 26.0, *) else {
                return OnDeviceError.unsupportedOS.errorDescription
            }
            switch SystemLanguageModel.default.availability {
            case .available:
                return nil
            case .unavailable(.appleIntelligenceNotEnabled):
                return "Turn on Apple Intelligence in System Settings to use the on-device engine."
            case .unavailable(.deviceNotEligible):
                return "This device doesn't support Apple Intelligence."
            case .unavailable(.modelNotReady):
                return "The on-device model is still downloading — try again shortly."
            case .unavailable(let other):
                return "On-device model unavailable: \(String(describing: other))"
            }
        #else
            return OnDeviceError.unsupportedOS.errorDescription
        #endif
    }

    static var isAvailable: Bool { availabilityMessage() == nil }
}

/// Assessment via Apple's on-device model. Text-only today: assessment needs
/// no vision (key facts are text). Photo import/regeneration stays on the
/// Ollama vision model until the Foundation Models image input ships in the
/// fall 2026 SDKs.
struct OnDeviceAssessmentAgent: Sendable {
    func assess(
        keyFacts: [String], intro: String, userText: String, userContext: String = ""
    ) async throws -> AssessmentResult {
        #if canImport(FoundationModels)
            guard #available(iOS 26.0, macOS 26.0, *) else {
                throw OnDeviceError.unsupportedOS
            }
            if let message = OnDeviceEngine.availabilityMessage() {
                throw OnDeviceError.unavailable(message)
            }
            let session = LanguageModelSession(
                instructions: AssessmentAgent.systemPrompt)
            let prompt = AssessmentAgent.userMessage(
                keyFacts: keyFacts, intro: intro, userText: userText,
                userContext: userContext)
            let response = try await session.respond(
                to: prompt, generating: GeneratedAssessment.self)
            let generated = response.content
            return AssessmentResult(
                contentScore: generated.contentScore,
                grammarScore: generated.grammarScore,
                vocabularyScore: generated.vocabularyScore,
                overallScore: generated.overallScore,
                coveredFacts: generated.coveredFacts,
                missedFacts: generated.missedFacts,
                corrections: generated.corrections.map {
                    Correction(
                        original: $0.original, corrected: $0.corrected,
                        explanation: $0.explanation)
                },
                nativeRewrite: generated.nativeRewrite,
                encouragement: generated.encouragement)
        #else
            throw OnDeviceError.unsupportedOS
        #endif
    }
}
