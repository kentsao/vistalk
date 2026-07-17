import SwiftData
import SwiftUI

@Observable @MainActor
final class PracticeViewModel {
    enum Phase: Equatable {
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

    func submit(
        scenario: Scenario, text: String, inputMode: String, context: ModelContext
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isScoring else { return }
        phase = .scoring(started: .now)
        preScore = nil

        let client = ModelConfig.makeClient()
        let keyFacts = scenario.keyFacts
        let intro = scenario.intro
        let references = scenario.referenceAnswers
        let userContext = scenario.userContext

        let useOnDevice = ModelConfig.useOnDeviceEngine

        task = Task {
            // Instant feedback while the LLM thinks (server engine only —
            // the on-device model has no embedding API).
            async let quick = useOnDevice
                ? nil
                : try? EmbeddingScorer(client: client)
                    .similarity(userText: trimmed, referenceAnswers: references)

            do {
                let result: AssessmentResult
                if useOnDevice {
                    result = try await OnDeviceAssessmentAgent().assess(
                        keyFacts: keyFacts, intro: intro, userText: trimmed,
                        userContext: userContext)
                } else {
                    let agent = AssessmentAgent(client: client)
                    async let slow = agent.assess(
                        keyFacts: keyFacts, intro: intro, userText: trimmed,
                        userContext: userContext)
                    preScore = await quick
                    result = try await slow
                }

                let attempt = Attempt(
                    userText: trimmed, inputMode: inputMode,
                    contentScore: result.contentScore,
                    grammarScore: result.grammarScore,
                    vocabularyScore: result.vocabularyScore,
                    nativeRewrite: result.nativeRewrite)
                attempt.scenario = scenario
                context.insert(attempt)
                ReviewScheduler.reschedule(scenario, score: result.derivedOverall)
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
    @State private var speech = SpeechService()
    @State private var text = ""
    @State private var typedBeforeRecording = ""
    @State private var usedVoice = false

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
                    .transition(.opacity)
            case .done(let result):
                ResultView(result: result, userText: text)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                HStack {
                    Button("Try again") {
                        model.reset()
                    }
                    .buttonStyle(.bordered)
                    Button("New description") {
                        text = ""
                        usedVoice = false
                        model.reset()
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .animation(.snappy, value: model.phase)
        .onChange(of: model.phase) { _, newPhase in
            switch newPhase {
            case .done: SoundService.shared.play(.success)
            case .failed: SoundService.shared.play(.error)
            default: break
            }
        }
        .sensoryFeedback(trigger: model.phase) { _, newPhase in
            switch newPhase {
            case .done: .success
            case .failed: .error
            case .scoring: .impact(weight: .light)
            case .idle: nil
            }
        }
        .onChange(of: speech.transcript) {
            guard speech.isRecording else { return }
            text = mergeTranscript(
                typed: typedBeforeRecording, transcript: speech.transcript)
        }
        .onDisappear { if speech.isRecording { speech.stop() } }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $text)
                .frame(minHeight: 120)
                .padding(8)
                .background(.background.secondary, in: .rect(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            speech.isRecording ? .red : .clear, lineWidth: 2)
                )
                .font(.body)
                .disabled(speech.isRecording)
            speechStatus
            HStack {
                micButton
                Text("\(text.split(separator: " ").count) words")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Check my English") {
                    SoundService.shared.play(.tap)
                    if speech.isRecording { speech.stop() }
                    model.submit(
                        scenario: scenario, text: text,
                        inputMode: usedVoice ? "voice" : "text",
                        context: context)
                }
                .buttonStyle(.beauty)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var micButton: some View {
        Button {
            if !speech.isRecording {
                typedBeforeRecording = text
                usedVoice = true
            }
            Task { await speech.toggle() }
        } label: {
            Label(
                speech.isRecording ? "Stop" : "Speak",
                systemImage: speech.isRecording ? "stop.circle.fill" : "mic.fill"
            )
            .foregroundStyle(speech.isRecording ? .red : Color.accentColor)
            .symbolEffect(.pulse, isActive: speech.isRecording)
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder
    private var speechStatus: some View {
        switch speech.state {
        case .denied:
            Label(
                "Microphone or speech access was declined — enable both in System Settings › Privacy to speak your answers.",
                systemImage: "mic.slash"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        case .unavailable(let reason):
            Label(reason, systemImage: "mic.slash")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .recording:
            Label(
                "Listening — speak your description, then press Stop.",
                systemImage: "waveform"
            )
            .font(.caption)
            .foregroundStyle(.red)
        case .idle:
            EmptyView()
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
                .contentTransition(.numericText())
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
