import SwiftData
import SwiftUI

/// "The model got the picture wrong" escape hatch: the learner writes what
/// the picture really shows, and the vision agent regenerates the key facts,
/// hints, and reference answers with that background treated as ground truth.
struct RefineScenarioView: View {
    @Bindable var scenario: Scenario
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    enum Phase: Equatable {
        case editing
        case regenerating(started: Date)
        case failed(String)
    }

    @State private var phase: Phase = .editing
    @State private var contextText = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                switch phase {
                case .editing:
                    Text(
                        "Tell your tutor what this picture really shows — names, places, objects the model may have gotten wrong. It will rewrite the facts and example answers with your information as the truth."
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    TextEditor(text: $contextText)
                        .frame(minHeight: 120)
                        .padding(8)
                        .background(.background.secondary, in: .rect(cornerRadius: 12))
                    Text("Example: “This is a night market in Taipei, not a supermarket. The yellow fruit is durian.”")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    HStack {
                        Spacer()
                        Button("Regenerate facts & answers") {
                            Task { await regenerate() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(
                            contextText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                case .regenerating(let started):
                    HStack(spacing: 10) {
                        ProgressView()
                        TimelineView(.periodic(from: started, by: 1)) { timeline in
                            let seconds = Int(timeline.date.timeIntervalSince(started))
                            Text("Re-reading the picture with your notes… \(seconds)s")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 40)
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                    Button("Try again") { phase = .editing }
                        .buttonStyle(.bordered)
                }
                Spacer()
            }
            .padding()
            .frame(minWidth: 380, minHeight: 300)
            .navigationTitle("Fix the facts")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(phase != .editing && !isFailed)
                }
            }
            .animation(.snappy, value: phase)
        }
        .onAppear { contextText = scenario.userContext }
    }

    private var isFailed: Bool {
        if case .failed = phase { return true }
        return false
    }

    private func regenerate() async {
        phase = .regenerating(started: .now)
        do {
            guard let imageURL = scenario.imageURL else {
                throw ImageDownscaler.DownscaleError.unreadable
            }
            let imageData = try Data(contentsOf: imageURL)
            let agent = VisionAgent(client: ModelConfig.makeClient())
            let draft = try await agent.makeDraft(
                fromImageData: imageData, userContext: contextText)

            scenario.title = draft.title
            scenario.intro = draft.intro
            scenario.difficulty = draft.difficulty
            scenario.keyFacts = draft.keyFacts
            scenario.hints = draft.hints
            scenario.referenceAnswers = draft.referenceAnswers
            scenario.userContext = contextText
            try context.save()
            dismiss()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
