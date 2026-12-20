// Daydreamer/Modules/Break/BreakOverlayView.swift
import SwiftUI
import Defaults

struct BreakOverlayView: View {
    @ObservedObject var appState: AppState
    let scene: BreakScene?
    /// When true, the background is provided by an NSView underneath (wallpaper/custom image/scene)
    var hasExternalBackground: Bool = false
    let onSkip: () -> Void
    let onLockScreen: () -> Void
    let skipController: BreakSkipController
    var isPreview = false

    // Quote picked once when the view appears (not on every re-render)
    @State private var currentQuote: Quote?
    /// Kept from the start of the break, so it doesn't change while the screen fades out.
    @State private var plannedTitle: String?
    @State private var hasAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var canSkip: Bool {
        skipController.canSkip(elapsedInBreak: appState.elapsedInBreak)
    }

    private var breakTitle: String {
        if let plannedTitle { return plannedTitle }
        let custom = Defaults[.breakMessageMode] == .custom ? Defaults[.customBreakTitle] : ""
        return custom.isEmpty ? L10n.string("Time to daydream") : custom
    }

    private var breakSubtitle: String {
        let custom = Defaults[.breakMessageMode] == .custom ? Defaults[.customBreakSubtitle] : ""
        return custom.isEmpty ? L10n.string("Look outside and let your mind wander") : custom
    }

    private var remainingSeconds: Int {
        if case .onBreak(let remaining) = appState.timerState {
            return max(0, Int(remaining))
        }
        return 0
    }

    /// 0 to 1 over the whole break.
    private var progress: Double {
        let total = appState.elapsedInBreak + Double(remainingSeconds)
        return total > 0 ? min(appState.elapsedInBreak / total, 1) : 0
    }

    var body: some View {
        ZStack {
            // A scene or image is drawn by an NSView underneath this hosting view.
            // Only draw the fallback gradient when there is neither.
            if scene != nil || hasExternalBackground {
                Color.clear
                    .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.08, blue: 0.27),
                        Color(red: 0.10, green: 0.04, blue: 0.24),
                        Color(red: 0.18, green: 0.11, blue: 0.41)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                // Scene label
                if let scene {
                    HStack(spacing: 4) {
                        Image(systemName: scene.icon)
                        Text(scene.localizedName)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 16)
                    .padding(.leading, 16)
                }

                Spacer()

                Text(L10n.format("Current time is %@", formattedTime))
                    .font(.system(size: 15))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.65))
                    .textShadow()
                    .padding(.bottom, 32)
                    .modifier(entrance(0))

                message
                    .textShadow()
                    .frame(maxWidth: 680) // a comfortable line length, however wide the screen
                    .padding(.horizontal, 40)
                    .padding(.bottom, 44)
                    .modifier(entrance(1))

                Text(String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60))
                    .font(.system(size: 72, weight: .ultraLight))
                    .foregroundStyle(.white.opacity(0.85))
                    .monospacedDigit()
                    .textShadow()
                    .background(BreathingHalo()) // outside the shadow, which would be redrawn with every breath
                    .padding(.bottom, 48)
                    .modifier(entrance(2))

                buttons
                    .animation(DaydreamerTheme.spring, value: canSkip)
                    .modifier(entrance(3))

                Spacer()

                VStack(spacing: 14) {
                    Text(isPreview ? L10n.string("Preview — press Esc to close") : skipController.hint(elapsedInBreak: appState.elapsedInBreak))
                        .font(.system(size: 13))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.5))
                        .textShadow()
                    progressBar
                }
                .padding(.bottom, 28)
                .modifier(entrance(3))
            }
            .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.975)
            .animation(.easeOut(duration: 0.8), value: hasAppeared)
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            plannedTitle = appState.activeBreakTitle
            pickQuoteIfNeeded()
            hasAppeared = true
        }
    }

    /// Time, message, countdown and buttons fade in one after the other.
    private func entrance(_ order: Int) -> EntranceFade {
        EntranceFade(isShown: hasAppeared, delay: reduceMotion ? 0 : 0.1 + Double(order) * 0.11)
    }

    @ViewBuilder private var message: some View {
        if let currentQuote {
            quote(currentQuote)
        } else {
            // Default / Custom: use Great Vibes for Latin scripts and serif fonts for CJK glyphs.
            VStack(spacing: 12) {
                Text(breakTitle)
                    .font(breakTitle.hasCJK ? .breakSerif(size: 48, for: breakTitle) : .custom("GreatVibes-Regular", size: 64))
                    .foregroundStyle(.white.opacity(0.92))

                Text(breakSubtitle)
                    .font(breakSubtitle.hasCJK ? .breakSerif(size: 18, for: breakSubtitle) : .system(size: 18, weight: .light, design: .serif))
                    .foregroundStyle(.white.opacity(0.65))
                    .italic(!breakSubtitle.hasCJK)
                    .lineSpacing(6)
            }
            .multilineTextAlignment(.center)
        }
    }

    /// The quote, its English original if that was translated, and its author.
    private func quote(_ quote: Quote) -> some View {
        VStack(spacing: 16) {
            let headline = quote.headline(in: L10n.language)
            Text(headline)
                .font(.breakSerif(size: 30, for: headline))
                .foregroundStyle(.white.opacity(0.92))
                .lineSpacing(10)

            if let original = quote.original(in: L10n.language) {
                Text(original)
                    .font(.system(size: 16, weight: .light, design: .serif))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineSpacing(5)
            }
            if let attribution = quote.attribution {
                Text(attribution)
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .multilineTextAlignment(.center)
    }

    private var buttons: some View {
        HStack(spacing: 16) {
            if isPreview {
                Button(action: onSkip) { Label(L10n.string("Close Preview"), systemImage: "xmark") }
            } else {
                if canSkip {
                    Button(action: onSkip) { Label(L10n.string("Skip Break"), systemImage: "forward.fill") }
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
                Button(action: onLockScreen) { Label(L10n.string("Lock Screen"), systemImage: "lock.fill") }
            }
        }
        .buttonStyle(BreakButtonStyle())
    }

    private var progressBar: some View {
        Capsule()
            .fill(.white.opacity(0.16))
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(DaydreamerTheme.accentAmber.opacity(0.85))
                    .frame(width: 220 * progress)
                    // Ticks arrive once a second; glide from one to the next.
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: progress)
            }
            .frame(width: 220, height: 2.5)
            .accessibilityElement()
            .accessibilityLabel(L10n.string("Break progress"))
            .accessibilityValue("\(Int(progress * 100))%")
    }

    private func pickQuoteIfNeeded() {
        if Defaults[.breakMessageMode] == .randomQuote && currentQuote == nil && appState.activeBreakTitle == nil {
            currentQuote = QuoteProvider.shared.randomQuote()
        }
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private var formattedTime: String {
        Self.timeFormatter.string(from: Date())
    }
}

private extension Font {
    static func breakSerif(size: CGFloat, for text: String) -> Font {
        if L10n.language == .ja || L10n.language == .ko {
            return .system(size: size, weight: .light, design: .serif)
        }
        if text.hasChinese {
            // Songti comes with macOS and avoids wide gaps after Chinese punctuation.
            return .custom("STSongti-SC-Light", size: size)
        }
        return .system(size: size, weight: .light, design: .serif)
    }
}

private extension String {
    var hasChinese: Bool { unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) } }
    var hasCJK: Bool {
        hasChinese || unicodeScalars.contains {
            (0x1100...0x11FF).contains($0.value) || // Hangul Jamo
            (0x3040...0x30FF).contains($0.value) || // Hiragana and Katakana
            (0xAC00...0xD7AF).contains($0.value)    // Hangul syllables
        }
    }
}

private extension View {
    /// Keeps text readable on the bright parts of a scene.
    func textShadow() -> some View { shadow(color: .black.opacity(0.3), radius: 10) }
}

private struct EntranceFade: ViewModifier {
    let isShown: Bool
    let delay: TimeInterval

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .animation(.easeOut(duration: 0.6).delay(delay), value: isShown)
    }
}

/// A soft glow to breathe along with: 4 seconds in, 4 seconds out.
private struct BreathingHalo: View {
    @State private var isExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(RadialGradient(
                colors: [DaydreamerTheme.accentAmber.opacity(0.22), DaydreamerTheme.accentAmber.opacity(0)],
                center: .center, startRadius: 0, endRadius: 170
            ))
            .frame(width: 340, height: 340)
            .scaleEffect(isExpanded ? 1.12 : 0.88)
            .opacity(isExpanded ? 1 : 0.5)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { isExpanded = true }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Frosted capsule.
struct BreakButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15))
            .foregroundStyle(.white.opacity(0.88))
            .padding(.horizontal, 24)
            .padding(.vertical, 11)
            .background(Capsule().fill(.ultraThinMaterial))
            .overlay(Capsule().strokeBorder(DaydreamerTheme.edgeHighlight, lineWidth: DaydreamerTheme.hairline))
            .contentShape(Capsule())
            .buttonFeedback(isPressed: configuration.isPressed)
    }
}
