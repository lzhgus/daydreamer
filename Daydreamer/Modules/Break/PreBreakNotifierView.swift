// Daydreamer/Modules/Break/PreBreakNotifierView.swift
import SwiftUI

/// Observable model so countdown updates don't recreate the view (preserves @State).
final class PreBreakViewModel: ObservableObject {
    @Published var countdown: Int = 0
    /// Countdown when the reminder appeared; the ring is full at this value.
    @Published var total: Int = 60
    @Published var timeSinceBreak: Int = 0
    @Published var canSnooze = true
    @Published var canSkip = true
    /// Snoozes and skips left, when limited.
    @Published var budgetSummary: String?
}

struct PreBreakNotifierView: View {
    @ObservedObject var model: PreBreakViewModel
    let onStartNow: () -> Void
    let onSnooze: (TimeInterval) -> Void
    let onSkip: () -> Void
    let onDismiss: () -> Void

    @State var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                if model.timeSinceBreak > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 9))
                        Text(L10n.format(model.timeSinceBreak == 1 ? "%lld min without a break" : "%lld mins without a break", model.timeSinceBreak))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.white.opacity(0.08)))
                }

                Spacer()

                Button(action: onDismiss) {
                    ZStack {
                        Circle()
                            .stroke(.white.opacity(0.15), lineWidth: 2)
                            .frame(width: 26, height: 26)
                        Circle()
                            .trim(from: 0, to: CGFloat(model.countdown) / CGFloat(model.total))
                            .stroke(DaydreamerTheme.accentAmber, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .frame(width: 26, height: 26)
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 1), value: model.countdown)
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
                }
                .buttonStyle(PlainFeedbackButtonStyle())
                .accessibilityLabel(L10n.string("Close"))
            }

            // Countdown
            Text(String(format: "%02d:%02d", model.countdown / 60, model.countdown % 60))
                .font(.system(size: 36, weight: .medium, design: .rounded))
                .foregroundStyle(DaydreamerTheme.cream)
                .monospacedDigit()

            // Message
            Text(model.budgetSummary ?? L10n.string("Almost time. Your eyes will appreciate a quick rest."))
                .font(.system(size: 13))
                .foregroundStyle(DaydreamerTheme.cream.opacity(0.7))

            // Action buttons — expand inline on hover
            HStack(spacing: 8) {
                pillButton(L10n.string("Start this break now"), highlighted: true, action: onStartNow)

                if expanded {
                    pillButton(L10n.string("+1m"), enabled: model.canSnooze, action: { onSnooze(60) })
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    pillButton(L10n.string("+5m"), enabled: model.canSnooze, action: { onSnooze(5 * 60) })
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    pillButton(L10n.string("Skip this break"), enabled: model.canSkip, action: onSkip)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                } else {
                    pillButton(L10n.string("Snooze") + "  \u{203A}", action: {
                        withAnimation(DaydreamerTheme.spring) { expanded = true }
                    })
                    .onHover { hovering in
                        if hovering && !expanded {
                            withAnimation(DaydreamerTheme.spring) { expanded = true }
                        }
                    }
                    .transition(.opacity)
                }
            }
            .padding(.top, 4)
        }
        .padding(20)
        .bannerSurface(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func pillButton(_ title: String, highlighted: Bool = false, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(WarmButtonStyle(isProminent: highlighted))
            .disabled(!enabled)
    }
}
