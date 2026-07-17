import SwiftData
import SwiftUI

@Observable @MainActor
final class PracticeViewModel {
    enum Phase {
        case idle
        case scoring(started: Date)
        case done(AssessmentResult)
        case failed(String)
    }

    var phase: Phase = .idle
    var preScore: Double?  // instant embedding similarity, 0...1

    private var task: Task<Void, Never>?

    var isScoring: Bool {
        if case .scoring = phase { return true }
        return false
    }

    func submit(scenario: Scenario, text: String, context: ModelContext) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isScoring else { return }
        phase = .scoring(started: .now)
        preScore = nil

        let client = ModelConfig.makeClient()
        let keyFacts = scenario.keyFacts
        let intro = scenario.intro
        let references = scenario.referenceAnswers

        task = Task {
            // Instant feedback while the LLM thinks.
            async let quick = try? EmbeddingScorer(client: client)
                .similarity(userText: trimmed, referenceAnswers: references)

            do {
                let agent = AssessmentAgent(client: client)
                async let slow = agent.assess(
                    keyFacts: keyFacts, intro: intro, userText: trimmed)
                preScore = await quick
                let result = try await slow

                let attempt = Attempt(
                    userText: trimmed, inputMode: "text",
                    contentScore: result.contentScore,
                    grammarScore: result.grammarScore,
                    vocabularyScore: result.vocabularyScore,
                    nativeRewrite: result.nativeRewrite)
                attempt.scenario = scenario
                context.insert(attempt)
                try? context.save()

                phase = .done(result)
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func reset() {
        task?.cancel()
        phase = .idle
        preScore = nil
    }
}

struct PracticeSection: View {
    let scenario: Scenario
    @Environment(\.modelContext) private var context
    @State private var model = PracticeViewModel()
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your description")
                .font(.headline)

            switch model.phase {
            case .idle, .failed:
                editor
                if case .failed(let message) = model.phase {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            case .scoring(let started):
                ScoringProgressView(started: started, preScore: model.preScore)
            case .done(let result):
                ResultView(result: result, userText: text)
                HStack {
                    Button("Try again") {
                        model.reset()
                    }
                    .buttonStyle(.bordered)
                    Button("New description") {
                        text = ""
                        model.reset()
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $text)
                .frame(minHeight: 120)
                .padding(8)
                .background(.background.secondary, in: .rect(cornerRadius: 12))
                .font(.body)
            HStack {
                Text("\(text.split(separator: " ").count) words")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Check my English") {
                    model.submit(scenario: scenario, text: text, context: context)
                }
                .buttonStyle(.borderedProminent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}

struct ScoringProgressView: View {
    let started: Date
    let preScore: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ProgressView()
                TimelineView(.periodic(from: started, by: 1)) { context in
                    let seconds = Int(context.date.timeIntervalSince(started))
                    Text("Your tutor is reading… \(seconds)s")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            if let preScore {
                Label(
                    "First impression: \(Int((preScore * 100).rounded()))% similar to a reference description",
                    systemImage: "bolt.fill"
                )
                .font(.callout)
                .foregroundStyle(.orange)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 12))
    }
}

struct ResultView: View {
    let result: AssessmentResult
    let userText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                ProgressRing(progress: Double(result.derivedOverall) / 100)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 6) {
                    ScoreBar(label: "Content", score: result.contentScore)
                    ScoreBar(label: "Grammar", score: result.grammarScore)
                    ScoreBar(label: "Vocabulary", score: result.vocabularyScore)
                }
            }

            if !result.encouragement.isEmpty {
                Label(result.encouragement, systemImage: "hand.thumbsup.fill")
                    .font(.callout)
                    .foregroundStyle(.green)
            }

            if !result.corrections.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Corrections")
                        .font(.headline)
                    ForEach(result.corrections, id: \.self) { fix in
                        CorrectionRow(fix: fix)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Like a native speaker")
                    .font(.headline)
                Text(result.nativeRewrite)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.blue.opacity(0.08), in: .rect(cornerRadius: 12))
            }

            if !result.missedFacts.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("You could also mention")
                        .font(.headline)
                    ForEach(result.missedFacts, id: \.self) { fact in
                        Label(fact, systemImage: "eye")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding()
        .background(.background.secondary, in: .rect(cornerRadius: 16))
    }
}

struct ScoreBar: View {
    let label: String
    let score: Int

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .frame(width: 76, alignment: .leading)
            Gauge(value: Double(score), in: 0...100) { EmptyView() }
                .gaugeStyle(.accessoryLinear)
                .tint(score >= 80 ? .green : score >= 50 ? .orange : .red)
            Text("\(score)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .frame(width: 30, alignment: .trailing)
        }
    }
}

struct CorrectionRow: View {
    let fix: Correction

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                Text(fix.original)
                    .strikethrough()
                    .foregroundStyle(.red)
                Image(systemName: "arrow.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(fix.corrected)
                    .foregroundStyle(.green)
            }
            .font(.callout)
            Text(fix.explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: .rect(cornerRadius: 10))
    }
}
