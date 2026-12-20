import Foundation

struct Quote: Codable, Equatable {
    let text: String
    let translation: String?
    let author: String

    /// nil when the author isn't known.
    var attribution: String? { ["", "-", "Unknown"].contains(author) ? nil : "— \(author)" }

    /// The translation for Chinese readers, if there is one, and the English text for everyone else.
    func headline(in language: AppLanguage) -> String { isTranslated(in: language) ? translation ?? text : text }

    /// The English text, when `headline` is a translation of it.
    func original(in language: AppLanguage) -> String? { isTranslated(in: language) ? text : nil }

    private func isTranslated(in language: AppLanguage) -> Bool { language == .zhHans && translation?.isEmpty == false }
}

/// Provides random quotes from the bundled JSON file. Fully offline.
final class QuoteProvider {
    static let shared = QuoteProvider()

    let quotes: [Quote]
    private var usedIndices: Set<Int> = []

    init(url: URL? = Bundle.main.url(forResource: "built-in-quotes", withExtension: "json")) {
        guard let url,
              let data = try? Data(contentsOf: url),
              let loaded = try? JSONDecoder().decode([Quote].self, from: data) else {
            print("[QuoteProvider] Failed to load built-in quotes")
            quotes = []
            return
        }
        quotes = loaded
    }

    /// Get a random quote, cycling through all before repeating.
    func randomQuote() -> Quote? {
        if usedIndices.count >= quotes.count {
            usedIndices.removeAll()
        }
        guard let idx = quotes.indices.filter({ !usedIndices.contains($0) }).randomElement() else { return nil }
        usedIndices.insert(idx)
        return quotes[idx]
    }
}
