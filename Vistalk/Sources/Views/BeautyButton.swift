import SwiftUI

/// The app's primary call-to-action style: gradient capsule with a soft
/// glow that presses down with a spring.
struct BeautyButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(
                LinearGradient(
                    colors: [Color.accentColor, Color.accentColor.opacity(0.7)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                in: .capsule
            )
            .foregroundStyle(.white)
            .opacity(isEnabled ? 1 : 0.45)
            .shadow(
                color: .accentColor.opacity(isEnabled ? 0.35 : 0),
                radius: configuration.isPressed ? 2 : 8,
                y: configuration.isPressed ? 1 : 4
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7),
                       value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == BeautyButtonStyle {
    static var beauty: BeautyButtonStyle { .init() }
}

extension Notification.Name {
    static let vistalkAddPhoto = Notification.Name("vistalkAddPhoto")
    static let vistalkNewTopic = Notification.Name("vistalkNewTopic")
    static let vistalkStartReview = Notification.Name("vistalkStartReview")
}
