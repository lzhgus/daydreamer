import Foundation
import Defaults

/// A small recurring health reminder, built in or added by the user.
struct NudgeItem: Codable, Identifiable, Equatable, Defaults.Serializable {
    var id = UUID().uuidString
    var title: String
    var subtitle: String
    /// SF Symbol name.
    var symbol: String
    /// Seconds of screen use between reminders.
    var interval: TimeInterval
    var isEnabled = true

    static func blink(every interval: TimeInterval) -> NudgeItem {
        NudgeItem(id: "blink", title: L10n.string("Blink"), subtitle: L10n.string("A few slow blinks keep your eyes moist"), symbol: "eye", interval: interval)
    }

    static func posture(every interval: TimeInterval) -> NudgeItem {
        NudgeItem(id: "posture", title: L10n.string("Check your posture"), subtitle: L10n.string("Sit tall and drop your shoulders"), symbol: "figure.stand", interval: interval)
    }

    /// Starting points for custom nudges. Each call makes new items.
    static var templates: [NudgeItem] {
        [
            NudgeItem(title: L10n.string("Drink water"), subtitle: L10n.string("Take a few sips"), symbol: "drop.fill", interval: 45 * 60),
            NudgeItem(title: L10n.string("Stretch"), subtitle: L10n.string("Loosen your neck and wrists"), symbol: "figure.flexibility", interval: 60 * 60),
            NudgeItem(title: L10n.string("New nudge"), subtitle: "", symbol: "bell.fill", interval: 30 * 60),
        ]
    }

    static let symbolChoices: [(symbol: String, name: String)] = [
        ("bell.fill", "Bell"), ("drop.fill", "Water"), ("figure.flexibility", "Stretch"), ("figure.walk", "Walk"),
        ("hand.raised.fill", "Hands"), ("lungs.fill", "Breathe"), ("cup.and.saucer.fill", "Tea"),
        ("pills.fill", "Medicine"), ("leaf.fill", "Nature"), ("heart.fill", "Heart"),
    ]

    /// The nudges currently switched on. Empty when nudges are off altogether.
    static func enabledFromSettings() -> [NudgeItem] {
        guard Defaults[.nudgesEnabled] else { return [] }
        var items = Defaults[.customNudges].filter(\.isEnabled)
        if Defaults[.postureNudgeEnabled] { items.insert(.posture(every: Defaults[.postureNudgeInterval]), at: 0) }
        if Defaults[.blinkNudgeEnabled] { items.insert(.blink(every: Defaults[.blinkNudgeInterval]), at: 0) }
        return items
    }
}
