import Foundation

/// Gentle spaced repetition on a forgetting-curve ladder.
///
/// Deliberately low-pressure: no daily quotas, no streaks, no notifications —
/// the home screen just surfaces what's due. Good performance climbs the
/// ladder (longer gaps), shaky performance repeats the current gap, poor
/// performance drops back to tomorrow.
enum ReviewScheduler {
    static let ladder = [1, 3, 7, 14, 30, 60]  // days

    static let advanceThreshold = 75  // remembered well -> longer gap
    static let repeatThreshold = 50  // partially -> same gap again

    static func nextIntervalDays(current: Int, score: Int) -> Int {
        if score >= advanceThreshold {
            return ladder.first(where: { $0 > current }) ?? ladder.last!
        }
        if score >= repeatThreshold {
            return max(current, ladder.first!)
        }
        return ladder.first!
    }

    static func reschedule(_ scenario: Scenario, score: Int, now: Date = .now) {
        let days = nextIntervalDays(
            current: scenario.reviewIntervalDays, score: score)
        scenario.reviewIntervalDays = days
        scenario.nextReviewAt = Calendar.current.date(
            byAdding: .day, value: days, to: now)
    }
}
