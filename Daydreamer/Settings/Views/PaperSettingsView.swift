import SwiftUI
import AppKit
import Defaults
import UniformTypeIdentifiers

struct PaperSettingsView: View {
    /// Shows hover previews on screen. Without it, the cards only change settings.
    var paperController: PaperController?

    @Default(.paperEnabled) var paperEnabled
    @Default(.paperLightPreset) var lightPreset
    @Default(.paperDarkPreset) var darkPreset
    @Default(.paperIntensities) var intensities
    @Default(.paperPinnedPresets) var pinned
    @Default(.paperThemeMode) var themeMode
    @Default(.paperLightStartHour) var lightStartHour
    @Default(.paperDarkStartHour) var darkStartHour
    @Default(.paperKeepMenuBarClean) var keepMenuBarClean
    @Default(.paperHideInScreenshots) var hideInScreenshots
    @Default(.paperAppFilterMode) var filterMode
    @Default(.paperExcludedApps) var excludedApps
    @Default(.paperIncludedApps) var includedApps
    @Default(.deskLampEnabled) var lampEnabled
    @Default(.deskLampConfig) var lamp
    @Default(.deskLampDarkModeOnly) var lampDarkModeOnly

    @Environment(\.colorScheme) private var colorScheme
    /// Which theme's texture is being edited. Starts with the one on screen.
    @State private var editing = PaperController.currentAppearance()

    var body: some View {
        Form {
            textureSection
            themeSection
            lampSection
            behaviorSection
            appsSection
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.string("Paper"))
        .onDisappear { paperController?.setPreview(nil) }
        .onChange(of: themeMode) { editing = PaperController.currentAppearance() }
        .onChange(of: colorScheme) { editing = PaperController.currentAppearance() }
    }

    // MARK: - Texture

    private var selectedPreset: Binding<PaperTexturePreset> { editing == .light ? $lightPreset : $darkPreset }

    private var intensity: Binding<Double> {
        // `intensities` is read so the view updates when the menu bar slider moves.
        Binding(
            get: { _ = intensities; return PaperController.intensity(of: selectedPreset.wrappedValue, for: editing) },
            set: { PaperController.setIntensity($0, of: selectedPreset.wrappedValue, for: editing) }
        )
    }

    private var textureSection: some View {
        Section(L10n.string("Paper Texture")) {
            Toggle(L10n.string("Enable paper texture"), isOn: $paperEnabled)
            Picker(L10n.string("Texture for"), selection: $editing) {
                Text(L10n.string("Light theme")).tag(PaperAppearance.light)
                Text(L10n.string("Dark theme")).tag(PaperAppearance.dark)
            }
            .pickerStyle(.segmented)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(PaperTexturePreset.allCases) { preset in
                    PaperTextureCard(
                        preset: preset,
                        appearance: editing,
                        isSelected: selectedPreset.wrappedValue == preset,
                        isPinned: pinned.contains(preset),
                        canPin: pinned.count < paperMaxPinned,
                        onSelect: { selectedPreset.wrappedValue = preset },
                        onTogglePin: { togglePin(preset) }
                    )
                    .onHover { paperController?.hover(.texture(preset, editing), isHovering: $0) }
                }
            }
            SettingsSlider(percent: L10n.string("Strength"), value: intensity)
            Text(L10n.format("Pin up to %lld textures to switch between them from the menu bar or with a shortcut.", paperMaxPinned))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func togglePin(_ preset: PaperTexturePreset) {
        if pinned.contains(preset) {
            pinned.removeAll { $0 == preset }
        } else if pinned.count < paperMaxPinned {
            pinned.append(preset)
        }
    }

    // MARK: - Theme

    private var themeSection: some View {
        Section(L10n.string("Light and Dark")) {
            Picker(L10n.string("Theme"), selection: $themeMode) {
                Text(L10n.string("Match system")).tag(PaperThemeMode.system)
                Text(L10n.string("By time of day")).tag(PaperThemeMode.schedule)
                Text(L10n.string("Always light")).tag(PaperThemeMode.light)
                Text(L10n.string("Always dark")).tag(PaperThemeMode.dark)
            }
            if themeMode == .schedule {
                hourPicker(L10n.string("Light from"), selection: $lightStartHour)
                hourPicker(L10n.string("Dark from"), selection: $darkStartHour)
            }
        }
    }

    private func hourPicker(_ title: String, selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
        }
    }

    // MARK: - Desk lamp

    private var lampSection: some View {
        Section(L10n.string("Desk Lamp")) {
            Toggle(L10n.string("Enable desk lamp"), isOn: $lampEnabled)
            let selected = DeskLampPreset.matching(lamp)
            LabeledContent(L10n.string("Preset"), value: selected?.name ?? L10n.string("Custom"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(DeskLampPreset.allCases) { preset in
                    DeskLampCard(preset: preset, isSelected: preset == selected) {
                        lamp = preset.config
                        lampEnabled = true
                    }
                    .onHover { paperController?.hover(.lamp(preset.config), isHovering: $0) }
                }
            }
            if lampEnabled {
                Picker(L10n.string("Position"), selection: $lamp.position) {
                    ForEach(DeskLampPosition.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                SettingsSlider(percent: L10n.string("Warmth"), value: $lamp.warmth)
                SettingsSlider(percent: L10n.string("Spread"), value: $lamp.spread)
                SettingsSlider(percent: L10n.string("Brightness"), value: $lamp.intensity)
                Toggle(L10n.string("Only in dark theme"), isOn: $lampDarkModeOnly)
            }
        }
    }

    // MARK: - Behavior

    private var behaviorSection: some View {
        Section(L10n.string("Behavior")) {
            Toggle(L10n.string("Keep menu bar clean"), isOn: $keepMenuBarClean)
            Toggle(L10n.string("Hide in screenshots and recordings"), isOn: $hideInScreenshots)
            Text(L10n.string("Some recording apps on recent macOS versions capture the overlay anyway."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var listedApps: Binding<[String]> { filterMode == .exclude ? $excludedApps : $includedApps }

    private var appsSection: some View {
        Section(L10n.string("Apps")) {
            Picker(L10n.string("Show paper and lamp"), selection: $filterMode) {
                Text(L10n.string("Everywhere except")).tag(PaperAppFilterMode.exclude)
                Text(L10n.string("Only in")).tag(PaperAppFilterMode.include)
            }
            ForEach(listedApps.wrappedValue, id: \.self) { bundleID in
                AppListRow(bundleID: bundleID, onRemove: { listedApps.wrappedValue.removeAll { $0 == bundleID } }) { EmptyView() }
            }
            if filterMode == .include && includedApps.isEmpty {
                Text(L10n.string("Add an app to see the overlay."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button(L10n.string("Add App…"), action: addApps)
        }
    }

    private func addApps() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = L10n.string("Add")
        guard panel.runModal() == .OK else { return }
        for id in panel.urls.compactMap({ Bundle(url: $0)?.bundleIdentifier }) where !listedApps.wrappedValue.contains(id) {
            listedApps.wrappedValue.append(id)
        }
    }
}

// MARK: - Components

private extension View {
    /// Shape and selection border shared by the texture and lamp cards.
    func swatchFrame(isSelected: Bool) -> some View {
        frame(height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(isSelected ? DaydreamerTheme.accentReadable : Color.secondary.opacity(0.25), lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(Rectangle())
    }
}

private struct DeskLampCard: View {
    let preset: DeskLampPreset
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 4) {
                ZStack {
                    DaydreamerTheme.charcoal
                    glow
                }
                .swatchFrame(isSelected: isSelected)
                Text(preset.name)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainFeedbackButtonStyle())
        .accessibilityLabel(preset.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The light on a small dark screen, stronger than the real one so it reads at this size.
    private var glow: some View {
        let lamp = preset.config
        let anchor = lamp.position.anchor
        let color = Color(red: lamp.rgb.red, green: lamp.rgb.green, blue: lamp.rgb.blue)
        let stops = zip(DeskLampConfig.stopAlphas, lamp.locations).map {
            Gradient.Stop(color: color.opacity($0 * 1.8), location: $1)
        }
        return EllipticalGradient(
            stops: stops,
            center: UnitPoint(x: anchor.x, y: 1 - anchor.y), // layers start at the bottom, SwiftUI at the top
            endRadiusFraction: (lamp.radius.width + lamp.radius.height) / 2
        )
        .opacity(lamp.intensity * 2)
    }
}

private struct PaperTextureCard: View {
    let preset: PaperTexturePreset
    let appearance: PaperAppearance
    let isSelected: Bool
    let isPinned: Bool
    let canPin: Bool
    let onSelect: () -> Void
    let onTogglePin: () -> Void

    @State private var tile: CGImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(action: onSelect) { swatch }
                .buttonStyle(.plain)
                .accessibilityLabel("\(preset.name), \(preset.subtitle)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .overlay(alignment: .topTrailing) { pinButton }
            Text(preset.name)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
            Text(preset.subtitle)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task(id: appearance) { tile = await PaperTextureGenerator.shared.tile(preset, appearance) }
    }

    private var swatch: some View {
        ZStack {
            appearance == .light ? Color(white: 0.98) : Color(white: 0.13)
            if let tile {
                // The real tile at Retina density, a little stronger than on screen so it reads when small.
                Image(decorative: tile, scale: 2)
                    .resizable(resizingMode: .tile)
                    .opacity(0.6)
            }
        }
        .swatchFrame(isSelected: isSelected)
    }

    private var pinButton: some View {
        Button(action: onTogglePin) {
            Image(systemName: isPinned ? "pin.fill" : "pin")
                .font(.system(size: 10))
                .foregroundStyle(isPinned ? DaydreamerTheme.accentReadable : .secondary)
                .padding(6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isPinned && !canPin)
        .help(isPinned ? L10n.string("Unpin") : L10n.string("Pin"))
        .accessibilityLabel(L10n.format(isPinned ? "Unpin %@" : "Pin %@", preset.name))
    }
}
