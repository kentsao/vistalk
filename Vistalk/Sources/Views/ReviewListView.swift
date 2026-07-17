import SwiftData
import SwiftUI

/// Scenarios whose forgetting-curve date has arrived. Deliberately gentle:
/// a plain list, no quotas, no guilt.
struct ReviewListView: View {
    @Query private var scenarios: [Scenario]

    private var due: [Scenario] {
        scenarios
            .filter(\.isDueForReview)
            .sorted { ($0.nextReviewAt ?? .distantPast) < ($1.nextReviewAt ?? .distantPast) }
    }

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 16)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(due) { scenario in
                    NavigationLink(value: scenario) {
                        ScenarioCard(scenario: scenario)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .navigationTitle("Review")
        .navigationDestination(for: Scenario.self) { scenario in
            ScenarioDetailView(scenario: scenario)
        }
        .overlay {
            if due.isEmpty {
                ContentUnavailableView(
                    "Nothing due",
                    systemImage: "checkmark.seal",
                    description: Text("Practice a scenario and it will come back here when it's time to refresh it.")
                )
            }
        }
    }
}

/// Home-screen banner shown only when something is due.
struct ReviewBanner: View {
    let dueCount: Int

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 28))
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("Review time")
                    .font(.headline)
                Text("\(dueCount) scenario\(dueCount == 1 ? "" : "s") ready for a quick refresh")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(.tertiary)
        }
        .padding()
        .background(.tint.opacity(0.1), in: .rect(cornerRadius: 16))
    }
}
