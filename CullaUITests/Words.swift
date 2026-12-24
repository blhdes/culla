//
//  Words.swift
//  CullaUITests
//

import XCTest

/// Culla's own translations, read from its catalog, so the robot looks for the
/// words that are really on screen. Asked for by their key, the English text.
struct Words {
    let language: String
    let locale: Locale
    private let translations: Bundle?

    private static let regions = [
        "en": "en_US", "es": "es_ES", "de": "de_DE", "fr": "fr_FR", "it": "it_IT", "ja": "ja_JP", "pt-BR": "pt_BR", "zh-Hans": "zh_CN",
    ]

    init(language: String) {
        self.language = language
        locale = Locale(identifier: Self.regions[language] ?? language)
        translations = Bundle(for: SandboxCase.self).path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))
    }

    /// «Galerías» for `Galleries`; «40 fotos» for `%lld photos` and 40.
    func text(_ key: String, _ values: [CVarArg] = []) -> String {
        let missing = "⚠️ " + key
        var found = translations?.localizedString(forKey: key, value: missing, table: nil) ?? missing
        // The English ones aren't all in the catalog: the key is the text.
        if found == missing, language == "en" { found = key }
        return values.isEmpty ? found : String(format: found, locale: locale, arguments: values)
    }

    /// What VoiceOver calls a photo in a grid: its kind, its day and its time.
    /// Two pieces, because how they're joined depends on iOS.
    func photo(_ date: Date) -> [String] {
        [date.formatted(Date.FormatStyle(date: .long, time: .omitted).locale(locale)),
         date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))]
    }

    /// A photo's date, as written under its card.
    func date(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).day().year().locale(locale))
    }

    /// A photo's date, as written in the share menu's title.
    func shortDate(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale))
    }
}

extension SandboxCase {
    /// The words on screen for one of Culla's texts.
    func t(_ key: String, _ values: CVarArg...) -> String { words.text(key, values) }

    /// A photo in a grid (calendar, gallery or trash), by its day and time.
    func gridPhoto(_ date: Date) -> XCUIElement {
        // «4 de enero» is also inside «24 de enero»: no digit may come before.
        let patterns = words.photo(date).map { "(.*\\D)?" + NSRegularExpression.escapedPattern(for: $0) + ".*" }
        return app.buttons.matching(NSPredicate(format: "label MATCHES %@ AND label MATCHES %@", patterns[0], patterns[1])).firstMatch
    }
}
