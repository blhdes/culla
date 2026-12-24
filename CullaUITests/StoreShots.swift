//
//  StoreShots.swift
//  CullaUITests
//
//  Takes the App Store screenshots, in every language. It isn't in Checks/ because
//  it answers no box of the list: scripts/device-test/device-test.sh shots runs it
//  and leaves them in store/screenshots/raw/<language>/<shot>.png.
//
//  What shows is one invented library, with real photos: culla/Sandbox/SandboxStore.swift.
//  Which screens and why, in the vault: Projects/Culla/Phases/phase-store-screenshots.md.
//

import XCTest

final class StoreShots: SandboxCase {
    // The App Store's own names, one test each: a language that fails doesn't take the rest with it.
    func test_en_US() throws { try shoot("en-US", language: "en") }
    func test_es_ES() throws { try shoot("es-ES", language: "es") }
    func test_de_DE() throws { try shoot("de-DE", language: "de") }
    func test_fr_FR() throws { try shoot("fr-FR", language: "fr") }
    func test_it() throws { try shoot("it", language: "it") }
    func test_ja() throws { try shoot("ja", language: "ja") }
    func test_pt_BR() throws { try shoot("pt-BR", language: "pt-BR") }
    func test_zh_Hans() throws { try shoot("zh-Hans", language: "zh-Hans") }

    private enum Look: String { case light, dark }

    private func shoot(_ locale: String, language: String) throws {
        var isFirst = true

        /// Opens the library, goes to the screen, and keeps it once everything has loaded.
        func shot(_ name: String, _ look: Look, hold: String? = nil, settings: [String: String] = [:], wait: TimeInterval = 3, _ goThere: () throws -> Void) throws {
            // Made once: the others open what the first one left.
            try open(isFirst ? .store : nil, hold: hold, language: language, settings: settings.merging(["appColorScheme": look.rawValue]) { mine, _ in mine })
            isFirst = false
            try goThere()
            rest(wait)
            try stayInFront()
            snap("shot__\(locale)", name)
        }

        /// The fifth gallery, the one for the sea, is under the finger.
        func holdOverTheSea() throws {
            let sea = try albumName(5)
            try waitForHome()
            try tap(startButton, "the start button")
            step = "waiting for the panel"
            guard sees(sea, within: 20) else { throw lost("The panel never opened over «\(sea)»") }
        }

        try shot("1-deck", .light, hold: "90 5", holdOverTheSea)
        try shot("1-deck-half", .light, hold: "38 5", holdOverTheSea)
        try shot("2-home", .dark) { try waitForHome() }
        try shot("3-insights", .light) { try openInsights() }
        try shot("4-duplicates", .dark) { try startSweep(from: "rafaga-01") }
        try shot("5-gallery", .light) {
            try openGalleries()
            try openGallery(albumName(1))
        }
        try shot("6-trash", .light) { try openTrash() }
        // The wall loads its photos and then fades in.
        try shot("7-wall", .dark, settings: ["dynamicBackgroundMode": "favourites", "dynamicBackgroundStyle": "mosaic"], wait: 6) { try waitForHome() }
    }

    /// The name of a gallery in this language, as the library itself says it.
    private func albumName(_ place: Int) throws -> String {
        guard let album = try now().library.album("album-tienda-\(place)") else { throw lost("The store's library has no gallery \(place)") }
        return album.name
    }
}
