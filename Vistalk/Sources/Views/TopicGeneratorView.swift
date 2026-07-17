import SwiftData
import SwiftUI

/// In-app topic generator: type any topic ("hospital", "night market"),
/// and the full pipeline runs locally — scenario drafts from the LLM,
/// openly licensed images from Openverse, facts re-grounded to the real
/// image by the vision model.
struct TopicGeneratorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    enum Phase: Equatable {
        case configure
        case working(step: String, index: Int, total: Int, started: Date)
        case failed(String)
    }

    @State private var phase: Phase = .configure
    @State private var topicName = ""
    @State private var count = 2

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                switch phase {
                case .configure:
                    Text("Your tutor invents scenes for any topic, finds an openly licensed photo for each, then studies the photo to write the facts you'll be scored on. Everything runs on your own hardware.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    TextField("Topic — e.g. hospital, night market, gym…", text: $topicName)
                        .textFieldStyle(.roundedBorder)
                    Stepper("Scenarios: \(count)", value: $count, in: 1...4)
                    Text("Each scenario takes about a minute to build.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    HStack {
                        Spacer()
                        Button("Generate topic") {
                            Task { await generate() }
                        }
                        .buttonStyle(.beauty)
                        .disabled(
                            topicName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                case .working(let step, let index, let total, let started):
                    VStack(alignment: .leading, spacing: 10) {
                        ProgressView(value: Double(index), total: Double(max(total, 1)))
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            TimelineView(.periodic(from: started, by: 1)) { timeline in
                                let seconds = Int(timeline.date.timeIntervalSince(started))
                                Text("\(step) — \(seconds)s")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 30)
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                    Button("Try again") { phase = .configure }
                        .buttonStyle(.bordered)
                }
                Spacer()
            }
            .padding()
            .frame(minWidth: 400, minHeight: 280)
            .navigationTitle("New topic")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isWorking)
                }
            }
            .animation(.snappy, value: phase)
        }
    }

    private var isWorking: Bool {
        if case .working = phase { return true }
        return false
    }

    private func generate() async {
        let topic = topicName.trimmingCharacters(in: .whitespacesAndNewlines)
        let total = count + 1  // +1 for the drafting step
        phase = .working(step: "Inventing \(count) scenes for “\(topic)”", index: 0, total: total, started: .now)
        do {
            let client = ModelConfig.makeClient()
            let drafts = try await ScenarioAgent(client: client)
                .generate(topic: topic, count: count)

            let topicID = "gen--\(slugify(topic))"
            let group = try existingOrNewTopic(id: topicID, name: topic)
            let openverse = OpenverseClient()
            var built = 0

            for (index, draft) in drafts.enumerated() {
                phase = .working(
                    step: "“\(draft.title)”: finding a photo",
                    index: index + 1, total: total, started: .now)
                guard
                    let image = try await openverse.fetchImage(
                        imageQuery: draft.imageQuery, topic: topic)
                else { continue }  // skip scenarios with no usable photo

                phase = .working(
                    step: "“\(draft.title)”: studying the photo, writing facts",
                    index: index + 1, total: total, started: .now)
                let jpeg = try ImageDownscaler.jpegData(from: image.data)
                let context_ = "This should be a scene for the topic “\(topic)”. "
                    + "Planned scene: \(draft.intro)"
                let grounded = try await VisionAgent(client: client)
                    .makeDraft(fromImageData: jpeg, userContext: context_)

                let scenarioID = "\(topicID)--\(slugify(grounded.title))-\(String(UUID().uuidString.prefix(4)).lowercased())"
                let fileName = try UserPhotoStore.save(jpegData: jpeg, scenarioID: scenarioID)
                let scenario = Scenario(
                    scenarioID: scenarioID,
                    title: grounded.title,
                    intro: grounded.intro,
                    difficulty: grounded.difficulty,
                    imageFile: fileName,
                    imageCredit: image.credit,
                    imageLicense: image.license,
                    keyFacts: grounded.keyFacts,
                    hints: grounded.hints,
                    referenceAnswers: grounded.referenceAnswers,
                    origin: "user"
                )
                scenario.topic = group
                context.insert(scenario)
                built += 1
            }
            guard built > 0 else {
                phase = .failed("No usable photos were found for “\(topic)” — try a broader topic name.")
                return
            }
            try context.save()
            SoundService.shared.play(.success)
            dismiss()
        } catch {
            SoundService.shared.play(.error)
            phase = .failed(error.localizedDescription)
        }
    }

    private func existingOrNewTopic(id: String, name: String) throws -> TopicGroup {
        let all = try context.fetch(
            FetchDescriptor<TopicGroup>(predicate: #Predicate { $0.topicID == id }))
        if let existing = all.first { return existing }
        let topic = TopicGroup(topicID: id, name: name)
        context.insert(topic)
        return topic
    }
}
