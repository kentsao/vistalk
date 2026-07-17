import SwiftData
import SwiftUI

struct ScenarioListView: View {
    let topic: TopicGroup

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 16)]

    private var scenarios: [Scenario] {
        topic.scenarios.sorted { $0.title < $1.title }
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(scenarios) { scenario in
                    NavigationLink(value: scenario) {
                        ScenarioCard(scenario: scenario)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .navigationTitle(topic.name.capitalized)
        .navigationDestination(for: Scenario.self) { scenario in
            ScenarioDetailView(scenario: scenario)
        }
    }
}

struct ScenarioCard: View {
    let scenario: Scenario

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScenarioImage(url: scenario.imageURL)
                .frame(height: 160)
                .clipped()
            VStack(alignment: .leading, spacing: 6) {
                Text(scenario.title)
                    .font(.headline)
                    .lineLimit(1)
                HStack {
                    DifficultyBadge(difficulty: scenario.difficulty)
                    Spacer()
                    if let best = scenario.bestScore {
                        Label("\(best)", systemImage: "star.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
            }
            .padding(12)
        }
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .modifier(HoverLift())
    }
}

struct ScenarioImage: View {
    let url: URL?

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            case .failure:
                placeholder(systemImage: "photo.badge.exclamationmark")
            case .empty:
                placeholder(systemImage: "photo")
            @unknown default:
                placeholder(systemImage: "photo")
            }
        }
    }

    private func placeholder(systemImage: String) -> some View {
        ZStack {
            Rectangle().fill(.quaternary)
            Image(systemName: systemImage)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
        }
    }
}

struct DifficultyBadge: View {
    let difficulty: String

    private var color: Color {
        switch difficulty {
        case "beginner": .green
        case "intermediate": .orange
        default: .red
        }
    }

    var body: some View {
        Text(difficulty.capitalized)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: .capsule)
            .foregroundStyle(color)
    }
}
