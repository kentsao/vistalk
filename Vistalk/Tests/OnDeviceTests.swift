import Foundation
import Testing

@testable import Vistalk

@Suite(.serialized)  // tests share the UserDefaults engine key
struct OnDeviceEngineTests {
    @Test func engineDefaultsToOllama() {
        UserDefaults.standard.removeObject(forKey: ModelConfig.engineKey)
        #expect(!ModelConfig.useOnDeviceEngine)
    }

    @Test func engineSettingSelectsOnDevice() {
        UserDefaults.standard.set("appleIntelligence", forKey: ModelConfig.engineKey)
        #expect(ModelConfig.useOnDeviceEngine)
        UserDefaults.standard.removeObject(forKey: ModelConfig.engineKey)
    }

    @Test func availabilityMessageIsHumanReadableWhenUnavailable() {
        // On CI and un-enabled machines this returns a message; when Apple
        // Intelligence is on it returns nil. Both are valid — what we pin
        // down is that it never crashes and any message is presentable.
        if let message = OnDeviceEngine.availabilityMessage() {
            #expect(!message.isEmpty)
            #expect(!message.contains("Error Domain"))  // no raw error dumps
        } else {
            #expect(OnDeviceEngine.isAvailable)
        }
    }

    /// Runs ONLY when the on-device model is actually available (Apple
    /// Intelligence enabled) — the real E2E for the on-device engine.
    @Test(.enabled(if: OnDeviceEngine.isAvailable))
    func onDeviceAssessmentScoresFlawedText() async throws {
        let result = try await OnDeviceAssessmentAgent().assess(
            keyFacts: [
                "A barista is steaming milk behind the counter",
                "There is a long line of customers waiting to order",
            ],
            intro: "You just walked into a busy coffee shop.",
            userText: "There is many peoples waiting for coffee.")
        #expect(result.grammarScore < 85)
        #expect(!result.nativeRewrite.isEmpty)
    }
}
