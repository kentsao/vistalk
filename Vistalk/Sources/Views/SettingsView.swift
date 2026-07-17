import SwiftUI

struct SettingsView: View {
    @AppStorage(ModelConfig.baseURLKey) private var baseURL = ModelConfig.defaultBaseURL
    @AppStorage(ModelConfig.chatModelKey) private var chatModel = ModelConfig.defaultChatModel
    @State private var probe: ProbeState = .unknown

    enum ProbeState { case unknown, checking, ok, unreachable }

    var body: some View {
        Form {
            Section("Local model server (Ollama)") {
                TextField("Server URL", text: $baseURL)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                TextField("Model", text: $chatModel)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                HStack {
                    Button("Test connection") {
                        probe = .checking
                        let client = ModelConfig.makeClient()
                        Task {
                            probe = await client.ping() ? .ok : .unreachable
                        }
                    }
                    switch probe {
                    case .unknown:
                        EmptyView()
                    case .checking:
                        ProgressView().controlSize(.small)
                    case .ok:
                        Label("Connected", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    case .unreachable:
                        Label("Not reachable", systemImage: "xmark.circle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            Section {
                Text(
                    """
                    On a Mac, run `ollama serve` and keep the default URL. \
                    On an iPhone, enter your Mac's address, e.g. \
                    http://your-mac.local:11434 — traffic stays on your \
                    local network.
                    """
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        #if os(macOS)
            .frame(minWidth: 420, minHeight: 260)
        #endif
    }
}
