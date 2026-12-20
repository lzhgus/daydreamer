// Daydreamer/Settings/Views/ScenesSettingsView.swift
import SwiftUI
import Defaults
import UniformTypeIdentifiers

struct ScenesSettingsView: View {
    let onPreviewBreak: () -> Void
    @Default(.selectedScene) var selectedScene
    @Default(.breakBackgroundMode) var backgroundMode
    @Default(.ambientSoundEnabled) var musicEnabled
    @Default(.ambientSoundVolume) var musicVolume
    @Default(.customMusicPath) var customMusicPath
    @Default(.customBackgroundImagePath) var customBgPath
    @Default(.breakMessageMode) var messageMode
    @Default(.customBreakTitle) var customTitle
    @Default(.customBreakSubtitle) var customSubtitle

    var body: some View {
        Form {
            // MARK: - Background
            Section(L10n.string("Break Background")) {
                Picker(L10n.string("Style"), selection: $backgroundMode) {
                    Label(L10n.string("Animated Scene"), systemImage: "sparkles")
                        .tag(BreakBackgroundMode.scene)
                    Label(L10n.string("Desktop Wallpaper"), systemImage: "photo")
                        .tag(BreakBackgroundMode.wallpaper)
                    Label(L10n.string("Custom Image"), systemImage: "photo.on.rectangle")
                        .tag(BreakBackgroundMode.customImage)
                }
                .pickerStyle(.radioGroup)

                if backgroundMode == .scene {
                    VStack(alignment: .leading, spacing: 10) {
                        LazyVGrid(columns: [
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)
                        ], spacing: 12) {
                            ForEach(BuiltInScenes.all) { scene in
                                SceneCard(
                                    scene: scene,
                                    isSelected: BuiltInScenes.find(id: selectedScene)?.id == scene.id,
                                    onSelect: { selectedScene = scene.id }
                                )
                            }
                        }
                    }
                    .padding(.top, 4)
                }

                if backgroundMode == .customImage {
                    HStack {
                        Text(L10n.string("Background image"))
                            .foregroundStyle(.secondary)
                            .font(.caption)
                        Spacer()
                        if let path = customBgPath, !path.isEmpty {
                            Text(URL(fileURLWithPath: path).lastPathComponent)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: 140)
                            Button(L10n.string("Clear")) { customBgPath = nil }
                                .font(.caption)
                        }
                        Button(customBgPath == nil ? L10n.string("Choose...") : L10n.string("Change...")) {
                            chooseImageFile()
                        }
                        .font(.caption)
                    }
                }

                HStack {
                    Text(L10n.string("See your break screen. Your timer and stats aren't affected."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.format("Preview Break (%llds)", Int(BreakPreviewController.duration)), action: onPreviewBreak)
                        .buttonStyle(WarmButtonStyle(isProminent: true))
                }
            }

            // MARK: - Break Message
            Section(L10n.string("Break Message")) {
                Picker(L10n.string("Style"), selection: $messageMode) {
                    Text(L10n.string("Default — \"Time to daydream\"")).tag(BreakMessageMode.default_)
                    Text(L10n.string("Random Quote — A new quote each break")).tag(BreakMessageMode.randomQuote)
                    Text(L10n.string("Custom — Your own text")).tag(BreakMessageMode.custom)
                }

                if messageMode == .randomQuote {
                    Text(L10n.string("Shows a different inspirational quote each time a break starts."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if messageMode == .custom {
                    TextField(L10n.string("Title"), text: $customTitle, prompt: Text(L10n.string("Time to daydream")))
                    TextField(L10n.string("Subtitle"), text: $customSubtitle, prompt: Text(L10n.string("Look outside and let your mind wander")))
                    Text(L10n.string("Leave blank to use the default text."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // MARK: - Music
            Section(L10n.string("Break Music")) {
                Toggle(L10n.string("Play music during break"), isOn: $musicEnabled)

                if musicEnabled {
                    HStack {
                        Text(L10n.string("Source"))
                            .foregroundStyle(.secondary)
                            .font(.caption)
                        Spacer()
                        if customMusicPath == nil || customMusicPath?.isEmpty == true {
                            Text(L10n.string("Shuffle — Music library"))
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 4).fill(DaydreamerTheme.accentAmber.opacity(0.18)))
                                .foregroundStyle(DaydreamerTheme.accentReadable)
                        } else {
                            Text(URL(fileURLWithPath: customMusicPath!).lastPathComponent)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: 140)

                            Button(L10n.string("Reset to Default")) {
                                customMusicPath = nil
                            }
                            .font(.caption)
                        }
                        Button(L10n.string("Choose File...")) {
                            chooseMusicFile()
                        }
                        .font(.caption)
                    }

                    Text(L10n.string("Plays a random track each break. Add your own audio files to ~/Library/Application Support/Daydreamer/Music to include them."))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    SettingsSlider(percent: L10n.string("Volume"), value: $musicVolume, step: 0.05)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.string("Scenes & Appearance"))
    }

    private func chooseImageFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.image].compactMap { $0 }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            let destDir = appSupportDir()
            let dest = destDir.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: dest)
            try? FileManager.default.copyItem(at: url, to: dest)
            customBgPath = dest.path
        }
    }

    private func chooseMusicFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.audio].compactMap { $0 }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            let destDir = appSupportDir()
            let dest = destDir.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: dest)
            try? FileManager.default.copyItem(at: url, to: dest)
            customMusicPath = dest.path
        }
    }

    private func appSupportDir() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("Daydreamer/UserMedia")
    }
}

// MARK: - Scene Card

struct SceneCard: View {
    let scene: BreakScene
    let isSelected: Bool
    let onSelect: () -> Void

    @State private var thumbnail: CGImage?
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 7) {
                preview
                Label(scene.localizedName, systemImage: scene.icon)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered && !reduceMotion ? 1.02 : 1)
        .offset(y: isHovered && !reduceMotion ? -2 : 0)
        .onHover { isHovered = $0 }
        .animation(DaydreamerTheme.spring, value: isHovered)
        .animation(DaydreamerTheme.spring, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .task { thumbnail = await Self.thumbnail(of: scene) }
    }

    private var preview: some View {
        let shape = RoundedRectangle(cornerRadius: DaydreamerTheme.cardRadius, style: .continuous)
        return Color.black
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 2).resizable().transition(.opacity)
                }
            }
            .animation(DaydreamerTheme.hover, value: thumbnail == nil)
            .clipShape(shape)
            .overlay(shape.strokeBorder(DaydreamerTheme.edgeHighlight, lineWidth: DaydreamerTheme.hairline))
            .overlay(shape.strokeBorder(
                DaydreamerTheme.accentAmber.opacity(isSelected ? 1 : isHovered ? 0.55 : 0), lineWidth: isSelected ? 2 : 1
            ))
            .shadow(color: .black.opacity(isHovered ? 0.28 : 0.10), radius: isHovered ? 10 : 3, y: isHovered ? 5 : 1)
    }

    /// One real frame of the scene, rendered off the main thread.
    private static func thumbnail(of scene: BreakScene) async -> CGImage? {
        await Task.detached(priority: .userInitiated) {
            MetalBreakSceneRenderer.renderThumbnail(scene: scene, size: CGSize(width: 640, height: 360))
        }.value
    }
}
