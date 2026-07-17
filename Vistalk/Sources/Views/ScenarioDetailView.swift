import SwiftData
import SwiftUI

struct ScenarioDetailView: View {
    let scenario: Scenario
    @State private var revealedHints = 0
    @State private var showRefineSheet = false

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

                Button {
                    showRefineSheet = true
                } label: {
                    Label(
                        "Something wrong with the facts? Tell your tutor about this picture",
                        systemImage: "wand.and.stars")
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding()
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(scenario.title)
        .toolbar {
            Button {
                showRefineSheet = true
            } label: {
                Label("Fix the facts", systemImage: "wand.and.stars")
            }
        }
        .sheet(isPresented: $showRefineSheet) {
            RefineScenarioView(scenario: scenario)
        }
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
                    SoundService.shared.play(.reveal)
                    withAnimation(.snappy) { revealedHints += 1 }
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

