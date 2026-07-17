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
                    .scrollTransition { content, phase in
                        content
                            .opacity(phase.isIdentity ? 1 : 0.35)
                            .scaleEffect(phase.isIdentity ? 1 : 0.94)
                    }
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

/// Image-forward card: the photo IS the card, with a scrim carrying the
/// title so imagery stays the hero (HIG: content first, chrome second).
struct ScenarioCard: View {
    let scenario: Scenario

    var body: some View {
        ScenarioImage(url: scenario.imageURL)
            .frame(height: 200)
            .clipped()
            .overlay(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [.clear, .black.opacity(0.75)],
                    startPoint: .center, endPoint: .bottom
                )
                .overlay(alignment: .bottomLeading) {
                    Text(scenario.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .shadow(radius: 2)
                        .padding(12)
                }
            }
            .overlay(alignment: .topLeading) {
                DifficultyBadge(difficulty: scenario.difficulty)
                    .padding(10)
            }
            .overlay(alignment: .topTrailing) {
                if scenario.isDueForReview {
                    Label("Review", systemImage: "clock.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: .capsule)
                        .padding(10)
                } else if let best = scenario.bestScore {
                    Label("\(best)", systemImage: "star.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: .capsule)
                        .padding(10)
                }
            }
            .clipShape(.rect(cornerRadius: 20))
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
