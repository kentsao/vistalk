import SwiftData
import SwiftUI

struct TopicListView: View {
    @Query(sort: \TopicGroup.name) private var topics: [TopicGroup]

    private let columns = [GridItem(.adaptive(minimum: 260), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(topics) { topic in
                        NavigationLink(value: topic) {
                            TopicCard(topic: topic)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle("Vistalk")
            .navigationDestination(for: TopicGroup.self) { topic in
                ScenarioListView(topic: topic)
            }
            .toolbar {
                NavigationLink {
                    SettingsView()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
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
        "restaurant": "🍽️", "city-park": "🌳",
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
