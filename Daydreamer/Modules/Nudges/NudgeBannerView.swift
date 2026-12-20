import SwiftUI

/// Warm charcoal glass capsule. Nudges due together share one banner and one Done button.
struct NudgeBannerView: View {
    let items: [NudgeItem]
    /// False when it replaces a banner that is already on screen.
    var animatesIn = true
    let onDone: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(items) { row($0) }
            }
            Button(L10n.string("Done"), action: onDone)
                .buttonStyle(WarmButtonStyle(isProminent: true))
            BannerCloseButton(action: onClose)
        }
        .padding(.leading, 18)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
        .bannerSurface(RoundedRectangle(cornerRadius: 28, style: .continuous), animatesIn: animatesIn)
    }

    private func row(_ item: NudgeItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .font(.system(size: 17))
                .foregroundStyle(DaydreamerTheme.accentAmber)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DaydreamerTheme.cream)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(DaydreamerTheme.cream.opacity(0.7))
                }
            }
            .lineLimit(1)
            .frame(maxWidth: 320, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
