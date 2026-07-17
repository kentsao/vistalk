import SwiftData
import SwiftUI

struct TopicListView: View {
    @Query(sort: \TopicGroup.name) private var topics: [TopicGroup]
    @Query private var allScenarios: [Scenario]
    @State private var showPhotoImport = false
    @State private var showTopicGenerator = false
    @State private var navPath = NavigationPath()
    @State private var topicToRename: TopicGroup?
    @State private var renameText = ""

    private let columns = [GridItem(.adaptive(minimum: 260), spacing: 16)]

    private var dueCount: Int { allScenarios.count(where: \.isDueForReview) }

    var body: some View {
        NavigationStack(path: $navPath) {
            ScrollView {
                VStack(spacing: 16) {
                    if dueCount > 0 {
                        NavigationLink(value: "review") {
                            ReviewBanner(dueCount: dueCount)
                        }
                        .buttonStyle(.plain)
                    }
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(topics) { topic in
                            NavigationLink(value: topic) {
                                TopicCard(topic: topic)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    renameText = topic.name
                                    topicToRename = topic
                                } label: {
                                    Label("Rename…", systemImage: "pencil")
                                }
                            }
                            .scrollTransition { content, phase in
                                content
                                    .opacity(phase.isIdentity ? 1 : 0.35)
                                    .scaleEffect(phase.isIdentity ? 1 : 0.94)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Vistalk")
            .navigationDestination(for: TopicGroup.self) { topic in
                ScenarioListView(topic: topic)
            }
            .navigationDestination(for: String.self) { destination in
                if destination == "review" { ReviewListView() }
            }
            .alert(
                "Rename topic",
                isPresented: .constant(topicToRename != nil),
                presenting: topicToRename
            ) { topic in
                TextField("Topic name", text: $renameText)
                Button("Rename") {
                    let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { topic.name = trimmed }
                    topicToRename = nil
                }
                Button("Cancel", role: .cancel) { topicToRename = nil }
            } message: { _ in
                Text("Right-click or long-press any topic to rename it.")
            }
            .toolbar {
                Button {
                    showTopicGenerator = true
                } label: {
                    Label("New topic", systemImage: "sparkles")
                }
                Button {
                    showPhotoImport = true
                } label: {
                    Label("Add photo", systemImage: "photo.badge.plus")
                }
                NavigationLink {
                    SettingsView()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
            .sheet(isPresented: $showPhotoImport) {
                ImportPhotoView()
            }
            .sheet(isPresented: $showTopicGenerator) {
                TopicGeneratorView()
            }
            .onReceive(NotificationCenter.default.publisher(for: .vistalkAddPhoto)) { _ in
                showPhotoImport = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .vistalkNewTopic)) { _ in
                showTopicGenerator = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .vistalkStartReview)) { _ in
                if navPath.isEmpty { navPath.append("review") }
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

/// Per-topic identity: SF Symbol + gradient, sized for glanceability.
struct TopicTheme {
    let symbol: String
    let colors: [Color]

    static func theme(for topicID: String) -> TopicTheme {
        if topicID.hasPrefix("gen--") {
            return .init(symbol: "sparkles", colors: [.purple, .indigo])
        }
        return switch topicID {
        case "coffee-shop": .init(symbol: "cup.and.saucer.fill", colors: [.brown, .orange])
        case "airport": .init(symbol: "airplane", colors: [.blue, .cyan])
        case "supermarket": .init(symbol: "cart.fill", colors: [.green, .mint])
        case "restaurant": .init(symbol: "fork.knife", colors: [.pink, .orange])
        case "city-park": .init(symbol: "tree.fill", colors: [.green, .teal])
        case "my-photos": .init(symbol: "photo.stack.fill", colors: [.indigo, .purple])
        default: .init(symbol: "bubble.left.and.text.bubble.right.fill", colors: [.indigo, .teal])
        }
    }

    var tile: some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            }
            .frame(width: 68, height: 68)
    }
}

struct TopicCard: View {
    let topic: TopicGroup

    var body: some View {
        HStack(spacing: 14) {
            TopicTheme.theme(for: topic.topicID).tile
            VStack(alignment: .leading, spacing: 4) {
                Text(topic.name.capitalized)
                    .font(.title3.bold())
                    .lineLimit(1)
                Text("\(topic.scenarios.count) scenarios")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            ProgressRing(progress: topic.progress)
                .frame(width: 46, height: 46)
        }
        .padding(16)
        .background(.background.secondary, in: .rect(cornerRadius: 20))
        .modifier(HoverLift())
    }
}

struct ProgressRing: View {
    let progress: Double
    @State private var drawn: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(.quaternary, lineWidth: 5)
            Circle()
                .trim(from: 0, to: drawn)
                .stroke(.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((drawn * 100).rounded()))%")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8).delay(0.15)) { drawn = progress }
        }
        .onChange(of: progress) {
            withAnimation(.easeOut(duration: 0.5)) { drawn = progress }
        }
    }
}

/// Lifts a card slightly on hover (macOS) — no-op on touch platforms.
struct HoverLift: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(hovering ? 1.02 : 1)
            .shadow(color: .black.opacity(hovering ? 0.14 : 0.05),
                    radius: hovering ? 10 : 4, y: hovering ? 6 : 2)
            .onHover { hovering = $0 }
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: hovering)
    }
}
