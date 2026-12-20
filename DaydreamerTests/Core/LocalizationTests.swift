import SwiftUI
import XCTest
@testable import Daydreamer

@MainActor
final class LocalizationTests: XCTestCase {
    private var launchArguments: [String: Any] = [:]

    override func setUp() async throws {
        launchArguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
    }

    override func tearDown() async throws {
        UserDefaults.standard.setVolatileDomain(launchArguments, forName: UserDefaults.argumentDomain)
    }

    /// Set like a launch argument, which wins over the stored setting without overwriting it.
    private func use(_ language: AppLanguage) {
        let arguments = launchArguments.merging(["appLanguage": language.rawValue]) { $1 }
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    private func table(_ language: AppLanguage) throws -> [String: String] {
        let url = try XCTUnwrap(Bundle.main.url(
            forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language.rawValue
        ))
        return try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String])
    }

    /// Conversions in the order they take their arguments, e.g. ["%lld", "%@"], plus `${name}` ones.
    private func placeholders(in text: String) throws -> [String] {
        try matches(of: #"%%|%(?:\d+\$)?[\d.]*(?:ll|l)?[@a-zA-Z]|\$\{\w+\}"#, in: text).map { $0[0] }
    }

    /// Each match as the whole text followed by the groups that took part in it.
    private func matches(of pattern: String, in text: String) throws -> [[String]] {
        try NSRegularExpression(pattern: pattern).matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
        }
    }

    // MARK: - Tables

    func test_tables_haveTheSameKeys() throws {
        let english = Set(try table(.en).keys)
        XCTAssertFalse(english.isEmpty)
        for language in AppLanguage.concreteLanguages where language != .en {
            let translated = Set(try table(language).keys)
            XCTAssertEqual(english.subtracting(translated), [], "Missing in \(language.rawValue)")
            XCTAssertEqual(translated.subtracting(english), [], "Extra in \(language.rawValue)")
        }
    }

    func test_tables_haveNoEmptyValues() throws {
        for language in AppLanguage.concreteLanguages {
            for (key, value) in try table(language) {
                XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(language): \(key)")
            }
        }
    }

    func test_tables_havePlaceholdersMatchingTheKey() throws {
        XCTAssertEqual(try placeholders(in: "%lld of %@, %.1fs, 100%%, ${minutes}"), ["%lld", "%@", "%.1f", "%%", "${minutes}"])
        for language in AppLanguage.concreteLanguages {
            for (key, value) in try table(language) {
                XCTAssertEqual(try placeholders(in: value), try placeholders(in: key), "\(language): \(key)")
            }
        }
    }

    // MARK: - Source code

    /// A key that isn't in the tables would silently show up in English.
    func test_everyKeyInTheSourceIsTranslated_andNoTranslationIsUnused() throws {
        // Put there by a build script: reading the repository from the app would need the user's permission.
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "AppSource", withExtension: "txt"))
        let source = try String(contentsOf: url, encoding: .utf8)
        let keys = Set(try table(.en).keys)

        // The second literal is the other branch of `L10n.format(condition ? "a" : "b", …)`.
        let call = #"L10n\.(?:string|format)\(\s*(?:[^"()\n]*\? )?"((?:[^"\\]|\\.)+)"(?: : "((?:[^"\\]|\\.)+)")?"#
        let used = try matches(of: call, in: source).flatMap { $0.dropFirst() }
            .map { $0.replacingOccurrences(of: "\\\"", with: "\"") }
        XCTAssertGreaterThan(used.count, 200)
        XCTAssertEqual(Set(used).subtracting(keys), [], "Not translated")

        let unused = keys.filter { key in
            let literal = key.replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "${minutes}", with: "\\(\\.$minutes)")
            return !source.contains("\"\(literal)\"")
        }
        XCTAssertEqual(unused, [], "Translated but not used")
    }

    func test_namesLookedUpByValue_areTranslated() throws {
        let names = BuiltInScenes.all.map(\.name) + ActivityType.allCases.map(\.rawValue)
            + NudgeItem.symbolChoices.map(\.name) + QuickLookPopoverView.Tab.allCases.map(\.rawValue)
        for language in AppLanguage.concreteLanguages {
            let keys = Set(try table(language).keys)
            XCTAssertEqual(Set(names).subtracting(keys), [], language.rawValue)
        }
    }

    // MARK: - Switching

    func test_switchingLanguage_appliesRightAway() {
        use(.en)
        XCTAssertEqual(L10n.string("Skip Break"), "Skip Break")
        XCTAssertEqual(PaperTexturePreset.classicMatte.name, "Classic Matte")
        XCTAssertEqual(L10n.locale.identifier, "en")
        use(.zhHans)
        XCTAssertEqual(L10n.string("Skip Break"), "跳过休息")
        XCTAssertEqual(L10n.format("Every %lld breaks", 4), "每 4 次休息")
        XCTAssertEqual(PaperTexturePreset.classicMatte.name, "经典哑光")
        XCTAssertEqual(BuiltInScenes.paperDusk.localizedName, "纸上暮色")
        XCTAssertEqual(BreakSkipController(difficulty: .balanced).hint(elapsedInBreak: 0), "3 秒后可跳过…")
        XCTAssertEqual(AppCommandError.invalidMinutes.message, "分钟数必须在 1 到 120 之间。")
        XCTAssertEqual(IdleReturnBanner.formatAway(3900), "1 小时 5 分")
        use(.ja)
        XCTAssertEqual(L10n.string("Skip Break"), "休憩をスキップ")
        XCTAssertEqual(PaperTexturePreset.classicMatte.name, "クラシック")
        XCTAssertEqual(L10n.format("Every %lld breaks", 4), "4回の休憩ごと")
        use(.ko)
        XCTAssertEqual(L10n.string("Skip Break"), "휴식 걸러뛰기")
        XCTAssertEqual(PaperTexturePreset.classicMatte.name, "클래식 매트")
        use(.es)
        XCTAssertEqual(L10n.string("Skip Break"), "Omitir descanso")
        XCTAssertEqual(PaperTexturePreset.classicMatte.name, "Mate clásico")
        use(.fr)
        XCTAssertEqual(L10n.string("Skip Break"), "Ignorer la pause")
        XCTAssertEqual(PaperTexturePreset.classicMatte.name, "Mat classique")
        use(.en)
        XCTAssertEqual(L10n.string("Skip Break"), "Skip Break")
    }

    func test_duration() {
        use(.en)
        XCTAssertEqual([20, 60, 120, 3600].map(L10n.duration), ["20 seconds", "1 minute", "2 minutes", "1 hour"])
        use(.zhHans)
        XCTAssertEqual([20, 60, 120, 3600].map(L10n.duration), ["20 秒", "1 分钟", "2 分钟", "1 小时"])
    }

    func test_unknownKey_fallsBackToItself() {
        use(.zhHans)
        XCTAssertEqual(L10n.string("Not a key"), "Not a key")
    }

    func test_matchSystem_followsPreferredLanguages() {
        func resolved(_ preferred: String...) -> AppLanguage { L10n.resolve(.system, preferredLanguages: preferred) }
        XCTAssertEqual(resolved("zh-Hans-CN", "en-US"), .zhHans)
        XCTAssertEqual(resolved("en-US", "zh-Hans-US"), .en)
        XCTAssertEqual(resolved("ja-JP"), .ja)
        XCTAssertEqual(resolved("ko-KR"), .ko)
        XCTAssertEqual(resolved("es-ES"), .es)
        XCTAssertEqual(resolved("fr-FR"), .fr)
        XCTAssertEqual(resolved("de-DE"), .en)
        XCTAssertEqual(resolved(), .en)
        XCTAssertEqual(L10n.resolve(.zhHans, preferredLanguages: ["en-US"]), .zhHans, "An explicit choice wins")
    }

    // MARK: - Quotes

    func test_quotes_leadWithTheTranslationInChinese() {
        let quote = Quote(text: "Begin.", translation: "开始吧。", author: "Lao Tzu")
        XCTAssertEqual(quote.headline(in: .zhHans), "开始吧。")
        XCTAssertEqual(quote.original(in: .zhHans), "Begin.")
        XCTAssertEqual(quote.headline(in: .en), "Begin.")
        XCTAssertNil(quote.original(in: .en))
        XCTAssertEqual(quote.attribution, "— Lao Tzu")
    }

    func test_quotes_withoutTranslation_stayInEnglish() {
        for translation in [nil, ""] {
            let quote = Quote(text: "Begin.", translation: translation, author: "Unknown")
            XCTAssertEqual(quote.headline(in: .zhHans), "Begin.")
            XCTAssertNil(quote.original(in: .zhHans), "Not shown twice")
            XCTAssertNil(quote.attribution)
        }
    }

    func test_builtInQuotes_areAllTranslated() {
        for quote in QuoteProvider().quotes { XCTAssertNotNil(quote.original(in: .zhHans), quote.text) }
    }

    // MARK: - Layout

    func test_fixedWidthLabels_fit() {
        func width(_ text: String, _ size: CGFloat) -> CGFloat {
            (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)]).width
        }
        for language in AppLanguage.concreteLanguages {
            use(language)
            for tab in SettingsTab.allCases { XCTAssertLessThanOrEqual(width(tab.shortName, 10), 68, tab.shortName) }
        }
        // Three pills share a Quick Look card: 320 - 2 * 14 - 2 * 12 wide. Their text may shrink to 75%.
        for language in AppLanguage.concreteLanguages {
            use(language)
            let longest = PaperTexturePreset.allCases.map { width($0.name, 11) }.sorted().suffix(paperMaxPinned)
            let padding = 2 * ProportionalRow.labelPadding
            let pills = ProportionalRow.widths(ideal: longest.map { $0 + padding }, in: 268)
            XCTAssertEqual(pills.reduce(0, +) + 2 * ProportionalRow.spacing, 268, accuracy: 0.001)
            for (pill, text) in zip(pills, longest) { XCTAssertGreaterThan((pill - padding) / text, 0.78, "\(language)") }
        }
    }
}
