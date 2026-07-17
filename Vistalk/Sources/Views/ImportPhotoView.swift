import PhotosUI
import SwiftData
import SwiftUI

/// Sheet flow: pick a photo → vision model builds a scenario from it →
/// it lands in the "My Photos" topic and behaves like any other scenario.
struct ImportPhotoView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    enum Phase: Equatable {
        case pick
        case generating(started: Date)
        case failed(String)
    }

    @State private var phase: Phase = .pick
    @State private var photoItem: PhotosPickerItem?
    @State private var showFileImporter = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                switch phase {
                case .pick:
                    picker
                case .generating(let started):
                    ProgressView()
                    TimelineView(.periodic(from: started, by: 1)) { timeline in
                        let seconds = Int(timeline.date.timeIntervalSince(started))
                        Text("Looking at your photo and writing the scenario… \(seconds)s")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Text("The vision model runs locally — this takes about a minute.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                    Button("Try another photo") { phase = .pick }
                        .buttonStyle(.bordered)
                }
            }
            .padding()
            .frame(minWidth: 360, minHeight: 240)
            .navigationTitle("Add your own photo")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onChange(of: photoItem) {
            guard let photoItem else { return }
            Task {
                if let data = try? await photoItem.loadTransferable(type: Data.self) {
                    await generate(from: data)
                } else {
                    phase = .failed("That photo couldn't be loaded.")
                }
            }
        }
        .animation(.snappy, value: phase)
    }

    @ViewBuilder
    private var picker: some View {
        Image(systemName: "photo.badge.plus")
            .font(.system(size: 44))
            .foregroundStyle(.secondary)
        Text("Practice describing your own pictures. The photo stays on this device; the model writes the scene facts, hints, and example answers.")
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
        PhotosPicker(selection: $photoItem, matching: .images) {
            Label("Choose from Photos", systemImage: "photo.on.rectangle")
        }
        .buttonStyle(.borderedProminent)
        #if os(macOS)
            Button {
                showFileImporter = true
            } label: {
                Label("Choose a file…", systemImage: "folder")
            }
            .buttonStyle(.bordered)
            .fileImporter(
                isPresented: $showFileImporter, allowedContentTypes: [.image]
            ) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    Task { await generate(from: data) }
                } else {
                    phase = .failed("That file couldn't be read.")
                }
            }
        #endif
    }

    private func generate(from imageData: Data) async {
        phase = .generating(started: .now)
        do {
            let jpeg = try ImageDownscaler.jpegData(from: imageData)
            let agent = VisionAgent(client: ModelConfig.makeClient())
            let draft = try await agent.makeDraft(fromImageData: jpeg)

            let scenarioID = "user--\(UUID().uuidString.lowercased())"
            let fileName = try UserPhotoStore.save(jpegData: jpeg, scenarioID: scenarioID)

            let scenario = Scenario(
                scenarioID: scenarioID,
                title: draft.title,
                intro: draft.intro,
                difficulty: draft.difficulty,
                imageFile: fileName,
                imageCredit: "Your photo",
                imageLicense: "personal",
                keyFacts: draft.keyFacts,
                hints: draft.hints,
                referenceAnswers: draft.referenceAnswers,
                origin: "user"
            )
            scenario.topic = try myPhotosTopic()
            context.insert(scenario)
            try context.save()
            dismiss()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func myPhotosTopic() throws -> TopicGroup {
        let id = "my-photos"
        let all = try context.fetch(
            FetchDescriptor<TopicGroup>(predicate: #Predicate { $0.topicID == id }))
        if let existing = all.first { return existing }
        let topic = TopicGroup(topicID: id, name: "My Photos")
        context.insert(topic)
        return topic
    }
}
