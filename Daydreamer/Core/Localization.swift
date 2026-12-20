import Defaults
import SwiftUI

enum AppLanguage: String, CaseIterable, Defaults.Serializable {
    case system = "system"
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case es = "es"
    case fr = "fr"

    static let concreteLanguages: [AppLanguage] = [.en, .zhHans, .ja, .ko, .es, .fr]

    /// Languages are listed in their own language, so anyone can find theirs.
    var displayName: String {
        switch self {
        case .system: return L10n.string("Match system")
        case .en: return "English"
        case .zhHans: return "简体中文"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .es: return "Español"
        case .fr: return "Français"
        }
    }
}

extension Defaults.Keys {
    static let appLanguage = Key<AppLanguage>("appLanguage", default: .system)
}

/// Looks up text in the app's own language setting. Keys are the English text; translations are in
/// `Resources/<language>.lproj/Localizable.strings`. Safe to call from any thread.
enum L10n {
    /// The language on screen: never `.system`.
    static var language: AppLanguage { resolve(Defaults[.appLanguage]) }

    /// For dates and weekday names.
    static var locale: Locale {
        Defaults[.appLanguage] == .system ? .autoupdatingCurrent : Locale(identifier: language.rawValue)
    }

    static func resolve(_ setting: AppLanguage, preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard setting == .system else { return setting }
        let available = AppLanguage.concreteLanguages.map(\.rawValue)
        return Bundle.preferredLocalizations(from: available, forPreferences: preferredLanguages).first
            .flatMap(AppLanguage.init) ?? .en
    }

    static func syncSystemLanguagePreference(_ setting: AppLanguage) {
        if setting == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([setting.rawValue], forKey: "AppleLanguages")
        }
    }

    static func string(_ key: String) -> String {
        bundles[language]?.localizedString(forKey: key, value: nil, table: nil) ?? key
    }

    static func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: string(key), arguments: args)
    }

    /// E.g. "20 seconds", "1 minute" or "1 hour". Whole units only.
    static func duration(_ seconds: TimeInterval) -> String {
        switch Int(seconds) {
        case 3600: return string("1 hour")
        case 60: return string("1 minute")
        case let seconds where seconds % 60 == 0 && seconds > 0: return format("%lld minutes", seconds / 60)
        case let seconds: return format("%lld seconds", seconds)
        }
    }

    private static let bundles: [AppLanguage: Bundle] = AppLanguage.concreteLanguages.reduce(into: [:]) { bundles, language in
        bundles[language] = Bundle.main.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:))
    }
}

extension View {
    /// Wrap the root view of a window in this, so it's rebuilt when the language changes.
    func followsAppLanguage() -> some View { modifier(FollowsAppLanguage()) }
}

private struct FollowsAppLanguage: ViewModifier {
    @Default(.appLanguage) private var language

    func body(content: Content) -> some View {
        content.id(language).environment(\.locale, L10n.locale)
    }
}
