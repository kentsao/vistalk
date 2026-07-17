import SwiftData
import SwiftUI

@main
struct VistalkApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [TopicGroup.self, Scenario.self, Attempt.self])
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @State private var importError: String?

    var body: some View {
        TopicListView()
            .task {
                do {
                    try SeedPackImporter.importIfNeeded(into: context)
                } catch {
                    importError = error.localizedDescription
                }
            }
            .alert("Couldn't load the scenario pack", isPresented: .constant(importError != nil)) {
                Button("OK") { importError = nil }
            } message: {
                Text(importError ?? "")
            }
    }
}
