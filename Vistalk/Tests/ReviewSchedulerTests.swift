import Foundation
import Testing

@testable import Vistalk

struct ReviewSchedulerTests {
    @Test func goodScoreClimbsTheLadder() {
        #expect(ReviewScheduler.nextIntervalDays(current: 0, score: 90) == 1)
        #expect(ReviewScheduler.nextIntervalDays(current: 1, score: 90) == 3)
        #expect(ReviewScheduler.nextIntervalDays(current: 3, score: 80) == 7)
        #expect(ReviewScheduler.nextIntervalDays(current: 30, score: 95) == 60)
    }

    @Test func ladderCapsAtLongestGap() {
        #expect(ReviewScheduler.nextIntervalDays(current: 60, score: 100) == 60)
    }

    @Test func middlingScoreRepeatsTheGap() {
        #expect(ReviewScheduler.nextIntervalDays(current: 7, score: 60) == 7)
        // never schedules "now": a first middling attempt still waits a day
        #expect(ReviewScheduler.nextIntervalDays(current: 0, score: 60) == 1)
    }

    @Test func poorScoreDropsBackToTomorrow() {
        #expect(ReviewScheduler.nextIntervalDays(current: 30, score: 30) == 1)
    }

    @Test func rescheduleStampsScenario() throws {
        let scenario = Scenario(
            scenarioID: "t", title: "t", intro: "i", difficulty: "beginner",
            imageFile: "x.jpg", imageCredit: "c", imageLicense: "l",
            keyFacts: ["f"], hints: ["h"], referenceAnswers: ["r"])
        let now = Date.now
        ReviewScheduler.reschedule(scenario, score: 90, now: now)
        #expect(scenario.reviewIntervalDays == 1)
        let next = try #require(scenario.nextReviewAt)
        #expect(Calendar.current.dateComponents([.day], from: now, to: next).day == 1)
        #expect(!scenario.isDueForReview)  // tomorrow, not today
    }
}

struct UserContextPromptTests {
    @Test func assessmentIncludesBackgroundInfoWhenPresent() {
        let message = AssessmentAgent.userMessage(
            keyFacts: ["a fact"], intro: "Intro.", userText: "Answer.",
            userContext: "This is a night market in Taipei.")
        #expect(message.contains("BACKGROUND INFO FROM THE LEARNER"))
        #expect(message.contains("night market in Taipei"))
        // facts still present and the description stays last
        #expect(message.contains("- a fact"))
        #expect(message.hasSuffix("LEARNER'S DESCRIPTION:\nAnswer."))
    }

    @Test func assessmentOmitsBlockWithoutContext() {
        let message = AssessmentAgent.userMessage(
            keyFacts: ["a fact"], intro: "Intro.", userText: "Answer.")
        #expect(!message.contains("BACKGROUND INFO"))
    }

    @Test func visionPromptTreatsContextAsGroundTruth() {
        let message = VisionAgent.userMessage(
            userContext: "The yellow fruit is durian.")
        #expect(message.contains("BACKGROUND INFORMATION"))
        #expect(message.contains("durian"))
        #expect(message.contains("treat as ground truth"))
        #expect(
            VisionAgent.userMessage(userContext: "  ")
                == "Create the scenario for this photo.")
    }
}
