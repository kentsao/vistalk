import SwiftUI

struct SettingsView: View {
    @AppStorage(ModelConfig.baseURLKey) private var baseURL = ModelConfig.defaultBaseURL
    @AppStorage(ModelConfig.chatModelKey) private var chatModel = ModelConfig.defaultChatModel
    @AppStorage(ModelConfig.engineKey) private var engine = "ollama"
    @AppStorage(SoundService.enabledKey) private var soundsEnabled = true
    @State private var probe: ProbeState = .unknown

    enum ProbeState { case unknown, checking, ok, unreachable }

    var body: some View {
        Form {
            Section("Feel") {
                Toggle("Interface sounds", isOn: $soundsEnabled)
                Text("Soft synthesized taps and chimes on key actions. Haptics on iPhone follow the system setting.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Assessment engine") {
                Picker("Engine", selection: $engine) {
                    Text("Ollama server").tag("ollama")
                    Text("Apple Intelligence (on-device)").tag("appleIntelligence")
                }
                .pickerStyle(.segmented)
                if engine == "appleIntelligence" {
                    if let message = OnDeviceEngine.availabilityMessage() {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else {
                        Label(
                            "Ready — assessments run entirely on this device.",
                            systemImage: "checkmark.circle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(.green)
                    }
                    Text("Photo import still uses the Ollama server: the on-device model accepts images starting with the fall 2026 update.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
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
