import SwiftData
import SwiftUI

struct TopicListView: View {
    @Query(sort: \TopicGroup.name) private var topics: [TopicGroup]
    @Query private var allScenarios: [Scenario]
    @State private var showPhotoImport = false
    @State private var topicToRename: TopicGroup?
    @State private var renameText = ""

    private let columns = [GridItem(.adaptive(minimum: 260), spacing: 16)]

    private var dueCount: Int { allScenarios.count(where: \.isDueForReview) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if dueCount > 0 {
                        NavigationLink {
                            ReviewListView()
                        } label: {
                            ReviewBanner(dueCount: dueCount)
                        }
                        .buttonStyle(.plain)
                    }
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(topics) { topic in
                            NavigationLink(value: topic) {
                                TopicCard(topic: topic)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    renameText = topic.name
                                    topicToRename = topic
                                } label: {
                                    Label("Rename…", systemImage: "pencil")
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Vistalk")
            .navigationDestination(for: TopicGroup.self) { topic in
                ScenarioListView(topic: topic)
            }
            .alert(
                "Rename topic",
                isPresented: .constant(topicToRename != nil),
                presenting: topicToRename
            ) { topic in
                TextField("Topic name", text: $renameText)
                Button("Rename") {
                    let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { topic.name = trimmed }
                    topicToRename = nil
                }
                Button("Cancel", role: .cancel) { topicToRename = nil }
            } message: { _ in
                Text("Right-click or long-press any topic to rename it.")
            }
            .toolbar {
                Button {
                    showPhotoImport = true
                } label: {
                    Label("Add photo", systemImage: "photo.badge.plus")
                }
                NavigationLink {
                    SettingsView()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
            .sheet(isPresented: $showPhotoImport) {
                ImportPhotoView()
            }
            .overlay {
                if topics.isEmpty {
                    ContentUnavailableView(
                        "No scenarios yet",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text("The bundled scenario pack failed to load.")
                    )
                }
            }
        }
    }
}

struct TopicCard: View {
    let topic: TopicGroup

    private static let emoji: [String: String] = [
        "coffee-shop": "☕️", "airport": "✈️", "supermarket": "🛒",
        "restaurant": "🍽️", "city-park": "🌳", "my-photos": "📸",
    ]

    var body: some View {
        HStack(spacing: 14) {
            Text(Self.emoji[topic.topicID] ?? "🗣️")
                .font(.system(size: 40))
            VStack(alignment: .leading, spacing: 4) {
                Text(topic.name.capitalized)
                    .font(.headline)
                Text("\(topic.scenarios.count) scenarios")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            ProgressRing(progress: topic.progress)
                .frame(width: 40, height: 40)
        }
        .padding()
        .background(.background.secondary, in: .rect(cornerRadius: 16))
    }
}

struct ProgressRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(.quaternary, lineWidth: 5)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((progress * 100).rounded()))%")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }
}
