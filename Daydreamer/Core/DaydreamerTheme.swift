import SwiftUI

/// Colors, shapes and motion shared by every Daydreamer surface.
enum DaydreamerTheme {
    /// Champagne amber, #E5A96C. Use as a fill or on dark surfaces.
    static let accentAmber = Color(red: 229 / 255, green: 169 / 255, blue: 108 / 255)
    /// `accentAmber`, deepened on light backgrounds so icons, text and charts stay readable.
    static let accentReadable = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 229 / 255, green: 169 / 255, blue: 108 / 255, alpha: 1)
            : NSColor(srgbRed: 0.64, green: 0.39, blue: 0.15, alpha: 1)
    })
    static let cream = Color(red: 0.97, green: 0.93, blue: 0.86)
    static let charcoal = Color(red: 0.16, green: 0.13, blue: 0.11)

    static let cardRadius: CGFloat = 12
    static let hairline: CGFloat = 0.5
    /// An edge lit from above. `primary` makes it work in light and dark mode.
    static let edgeHighlight = LinearGradient(
        colors: [.primary.opacity(0.26), .primary.opacity(0.06)], startPoint: .top, endPoint: .bottom
    )

    static let spring = Animation.spring(response: 0.34, dampingFraction: 0.84)
    static let hover = Animation.easeOut(duration: 0.15)

    /// Transparent margin around floating banners, so their shadow isn't cut off by the window.
    static let bannerMargin: CGFloat = 24
}

// MARK: - Surfaces

extension View {
    /// Card inside a panel. Follows light and dark mode.
    func cardSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: DaydreamerTheme.cardRadius, style: .continuous)
        return background(shape.fill(.quaternary.opacity(0.5)))
            .overlay(shape.strokeBorder(DaydreamerTheme.edgeHighlight, lineWidth: DaydreamerTheme.hairline))
    }

    /// A floating banner: warm charcoal glass, always dark, that springs in when it appears.
    func bannerSurface(_ shape: some InsettableShape, animatesIn: Bool = true) -> some View {
        background {
            shape.fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.3), radius: 12, y: 5)
                .overlay(shape.fill(DaydreamerTheme.charcoal.opacity(0.74)))
                .overlay(shape.strokeBorder(DaydreamerTheme.edgeHighlight, lineWidth: DaydreamerTheme.hairline))
        }
        .fixedSize()
        .modifier(SpringEntrance(isEnabled: animatesIn))
        .padding(DaydreamerTheme.bannerMargin)
        .environment(\.colorScheme, .dark)
    }

    /// Brightens under the pointer and gives way a little when pressed.
    func buttonFeedback(isPressed: Bool) -> some View {
        modifier(ButtonFeedback(isPressed: isPressed))
    }
}

private struct SpringEntrance: ViewModifier {
    let isEnabled: Bool
    @State private var hasAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isShown = hasAppeared || !isEnabled
        content
            .scaleEffect(isShown || reduceMotion ? 1 : 0.92, anchor: .top)
            .offset(y: isShown || reduceMotion ? 0 : -10)
            .opacity(isShown ? 1 : 0)
            .onAppear { withAnimation(DaydreamerTheme.spring) { hasAppeared = true } }
    }
}

private struct ButtonFeedback: ViewModifier {
    let isPressed: Bool
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .brightness(isHovered && isEnabled ? 0.06 : 0)
            .scaleEffect(isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { isHovered = $0 }
            .animation(DaydreamerTheme.hover, value: isHovered)
            .animation(DaydreamerTheme.spring, value: isPressed)
    }
}

// MARK: - Buttons

/// Capsule button. Prominent ones are filled with amber.
struct WarmButtonStyle: ButtonStyle {
    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: isProminent ? .semibold : .medium))
            .lineLimit(1)
            .foregroundStyle(isProminent ? AnyShapeStyle(DaydreamerTheme.charcoal) : AnyShapeStyle(.primary))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Capsule().fill(isProminent ? AnyShapeStyle(DaydreamerTheme.accentAmber) : AnyShapeStyle(.primary.opacity(0.09))))
            .overlay(Capsule().strokeBorder(DaydreamerTheme.edgeHighlight, lineWidth: DaydreamerTheme.hairline))
            .contentShape(Capsule())
            .buttonFeedback(isPressed: configuration.isPressed)
    }
}

/// The small x in the corner of a banner.
struct BannerCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(Circle().fill(.primary.opacity(0.07)))
                .contentShape(Circle())
        }
        .buttonStyle(PlainFeedbackButtonStyle())
        .accessibilityLabel(L10n.string("Close"))
    }
}

/// Leaves the label as it is and only adds hover and press feedback.
struct PlainFeedbackButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.buttonFeedback(isPressed: configuration.isPressed)
    }
}
