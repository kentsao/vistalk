import SwiftData
import SwiftUI

struct ScenarioDetailView: View {
    let scenario: Scenario
    @State private var revealedHints = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScenarioImage(url: scenario.imageURL)
                    .frame(maxHeight: 340)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay(alignment: .bottomTrailing) {
                        Text("📷 \(scenario.imageCredit) · \(scenario.imageLicense)")
                            .font(.caption2)
                            .padding(6)
                            .background(.ultraThinMaterial, in: .capsule)
                            .padding(8)
                    }

                HStack {
                    DifficultyBadge(difficulty: scenario.difficulty)
                    Spacer()
                    if !scenario.attempts.isEmpty {
                        Text("\(scenario.attempts.count) attempt(s)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(scenario.intro)
                    .font(.title3)

                Text("Describe what you see in the picture — in your own words, in English.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                hintsSection

                PracticeSection(scenario: scenario)
            }
            .padding()
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(scenario.title)
    }

    private var hintsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<revealedHints, id: \.self) { i in
                Label(scenario.hints[i], systemImage: "lightbulb")
                    .font(.callout)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.yellow.opacity(0.12), in: .rect(cornerRadius: 10))
            }
            if revealedHints < scenario.hints.count {
                Button {
                    revealedHints += 1
                } label: {
                    Label(
                        revealedHints == 0
                            ? "Need a hint?"
                            : "Another hint (\(scenario.hints.count - revealedHints) left)",
                        systemImage: "lightbulb")
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

/// Milestone 2 stub: input UI is real, the scoring engine lands in milestone 3.
struct PracticeSection: View {
    let scenario: Scenario
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your description")
                .font(.headline)
            TextEditor(text: $text)
                .frame(minHeight: 120)
                .padding(8)
                .background(.background.secondary, in: .rect(cornerRadius: 12))
                .font(.body)
            HStack {
                Spacer()
                Button("Check my English") {}
                    .buttonStyle(.borderedProminent)
                    .disabled(true)
            }
            Text("Scoring, corrections, and the native rewrite arrive in milestone 3 (local assessment agent).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
