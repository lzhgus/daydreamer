import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Picks an app from the ones running, or from disk.
struct AddAppMenu: View {
    let onAdd: (_ bundleID: String, _ name: String) -> Void

    var body: some View {
        Menu(L10n.string("Add App…")) {
            // Built when the settings view updates, so a just-launched app may need "Choose".
            ForEach(runningApps, id: \.bundleID) { app in
                Button(app.name) { onAdd(app.bundleID, app.name) }
            }
            Divider()
            Button(L10n.string("Choose from Disk…"), action: chooseFromDisk)
        }
        .fixedSize()
    }

    private var runningApps: [(bundleID: String, name: String)] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0 != .current }
            .compactMap { app in
                guard let id = app.bundleIdentifier, let name = app.localizedName, seen.insert(id).inserted else { return nil }
                return (id, name)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func chooseFromDisk() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = L10n.string("Add")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier else { continue }
            onAdd(id, FileManager.default.displayName(atPath: url.path))
        }
    }
}

/// An app's icon and name, followed by controls for it and a remove button.
struct AppListRow<Controls: View>: View {
    let bundleID: String
    var fallbackName: String?
    let onRemove: () -> Void
    @ViewBuilder var controls: Controls

    var body: some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        let name = url.map { FileManager.default.displayName(atPath: $0.path) } ?? fallbackName ?? bundleID
        HStack {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .frame(width: 18, height: 18)
            }
            Text(name)
            Spacer()
            controls
            Button(action: onRemove) { Image(systemName: "minus.circle") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel(L10n.format("Remove %@", name))
        }
    }
}
