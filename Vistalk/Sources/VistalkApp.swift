import SwiftData
import SwiftUI

@main
struct VistalkApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [TopicGroup.self, Scenario.self, Attempt.self])
        .commands {
            CommandGroup(after: .newItem) {
                Button("Add Photo…") {
                    NotificationCenter.default.post(name: .vistalkAddPhoto, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                Button("New Topic…") {
                    NotificationCenter.default.post(name: .vistalkNewTopic, object: nil)
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                Divider()
                Button("Start Review") {
                    NotificationCenter.default.post(name: .vistalkStartReview, object: nil)
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }

        #if os(macOS)
            Settings {
                SettingsView()
            }
            .modelContainer(for: [TopicGroup.self, Scenario.self, Attempt.self])
        #endif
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
