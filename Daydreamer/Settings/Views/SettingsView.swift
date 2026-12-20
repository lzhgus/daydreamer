import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "General"
    case breakSchedule = "Break Schedule"
    case focusOn = "Focus On"
    case paper = "Paper"
    case smartPause = "Smart Pause"
    case wellness = "Wellness"
    case scenes = "Scenes & Appearance"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: return "gearshape.fill"
        case .breakSchedule: return "timer"
        case .focusOn: return "eye.fill"
        case .paper: return "doc.richtext.fill"
        case .smartPause: return "pause.circle.fill"
        case .wellness: return "heart.text.square.fill"
        case .scenes: return "paintbrush.fill"
        }
    }

    var shortName: String {
        switch self {
        case .general: return L10n.string("General")
        case .breakSchedule: return L10n.string("Breaks")
        case .focusOn: return L10n.string("Focus")
        case .paper: return L10n.string("Paper")
        case .smartPause: return L10n.string("Pause")
        case .wellness: return L10n.string("Wellness")
        case .scenes: return L10n.string("Scenes")
        }
    }
}

struct SettingsView: View {
    let onPreviewBreak: () -> Void
    var onCheckForUpdates: (() -> Void)?
    var paperController: PaperController?
    @State var selectedTab: SettingsTab = .general
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            // Sidebar — always visible, compact icon strip
            sidebar

            // Divider
            Rectangle()
                .fill(.white.opacity(0.06))
                .frame(width: 1)

            // Content
            VStack(spacing: 0) {
                detailContent
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 640, minHeight: 440)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(DaydreamerTheme.accentAmber)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 2) {
            ForEach(SettingsTab.allCases) { tab in
                sidebarButton(tab)
            }
            Spacer()
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .frame(width: 80)
        .background(.ultraThinMaterial)
    }

    private func sidebarButton(_ tab: SettingsTab) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : DaydreamerTheme.spring) {
                selectedTab = tab
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.icon)
                    .font(.system(size: 17))
                    .foregroundStyle(selectedTab == tab ? AnyShapeStyle(DaydreamerTheme.accentReadable) : AnyShapeStyle(.secondary))
                    .frame(width: 40, height: 40)
                    .background {
                        if selectedTab == tab {
                            let shape = RoundedRectangle(cornerRadius: DaydreamerTheme.cardRadius, style: .continuous)
                            shape.fill(DaydreamerTheme.accentAmber.opacity(0.18))
                                .overlay(shape.strokeBorder(DaydreamerTheme.edgeHighlight, lineWidth: DaydreamerTheme.hairline))
                                .matchedGeometryEffect(id: "selection", in: selection)
                        }
                    }

                Text(tab.shortName)
                    .font(.system(size: 10, weight: selectedTab == tab ? .semibold : .regular))
                    .foregroundStyle(selectedTab == tab ? .primary : .secondary)
            }
            .frame(width: 68, height: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainFeedbackButtonStyle())
        .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
    }

    // MARK: - Detail Content

    @ViewBuilder
    private var detailContent: some View {
        switch selectedTab {
        case .general: GeneralSettingsView(onCheckForUpdates: onCheckForUpdates)
        case .breakSchedule: BreakScheduleSettingsView()
        case .focusOn: FocusOnSettingsView()
        case .paper: PaperSettingsView(paperController: paperController)
        case .smartPause: SmartPauseSettingsView()
        case .wellness: WellnessSettingsView()
        case .scenes: ScenesSettingsView(onPreviewBreak: onPreviewBreak)
        }
    }
}
