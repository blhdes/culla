//
//  S09_Languages.swift
//  CullaUITests
//
//  Section 9 of the list: Culla in English and in German.
//

import XCTest

final class S09_Languages: SandboxCase {
    func test1_english() throws { try look(in: "en", "English") }
    func test2_german() throws { try look(in: "de", "German") }

    /// Every text it looks for comes from Culla's own catalog, in that language.
    private func look(in language: String, _ name: String) throws {
        covers("C9.1")
        try open(galleries: [Pretend.dog.id], day: Pretend.looseDay, withHints: true, language: language)

        // One of the pretend albums has no name.
        try openAlbums()
        let nameless = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Untitled"))).firstMatch
        for _ in 0..<8 where !nameless.exists { try drag(from: CGPoint(x: 0.5, y: 0.75), to: CGPoint(x: 0.5, y: 0.45), hold: 0.2) }
        check("C9.1", "In \(name), an album without a name is «\(t("Untitled"))»", nameless.exists)
        snap("C9.1", "\(language)-albums")
        try tap(t("Cancel"))

        // The guide, and the summary two minutes later.
        try waitForHome()
        try setTimer(minutes: 2)
        try startDeck()
        _ = find(t("Sort"), within: 6)
        rest(0.6)
        check("C9.1", "In \(name), the guide to the gestures", ["Favourite", "Sort", "Dismiss", "Share"].allSatisfy { sees(t($0)) })
        snap("C9.1", "\(language)-guide")
        spot(CGPoint(x: 0.5, y: 0.8)).tap()
        rest(0.5)
        try dismissCard()
        step = "waiting for the two minutes to pass"
        guard find(t("Session Complete"), within: 135) != nil else { throw lost("The summary never showed") }
        rest(0.6)
        check("C9.1", "In \(name), the summary of a session",
              ["Time", "Reviewed", "Sorted", "summary.dismissed", "Galleries", "Keep Going", "Done"].allSatisfy { sees(t($0)) })
        snap("C9.1", "\(language)-summary")
        try tap(t("Done"))

        // The duplicates, from the first pair to the end.
        try startSweep(from: Pretend.photo("rafaga", 1))
        rest(0.6)
        let words = try screen().map(\.label)
        check("C9.1", "In \(name), a pair of duplicates", words.contains(t("%lld of %lld duplicates", 1, 4))
              && ["Original", "Duplicate"].allSatisfy { word in words.contains { $0.hasPrefix(t(word) + ",") } })
        snap("C9.1", "\(language)-duplicates")
        for _ in 0..<4 {
            try tap(t("Skip"))
            rest(0.4)
        }
        check("C9.1", "In \(name), the end of the duplicates",
              sees(t("Sweep complete"), within: 4) && sees(t("%lld duplicates found — %lld marked for deletion", 4, 0)) && sees(t("Pick Another Photo")))
        try tap(t("Done"))

        // The chart needs something to show. Back to Cullaing: «Duplicados» has no start button.
        try choose(mode: "Cullaing")
        try openTrash()
        try tap(t("Delete All"))
        try answerDelete(true)
        rest(3)
        try tap(t("Done"))
        try openInsights()
        try need(app.staticTexts[t("photos sorted")], "the numbers of Estadísticas")
        check("C9.1", "In \(name), the chart and its card", sees(title: t("Last 7 days")))
        if language != "en" {
            check("C9.1", "In \(name), the streaks above it", !sees("Current") && !sees("Best"), "They still say «Current» and «Best»")
        }
        try drag(from: CGPoint(x: 0.5, y: 0.75), to: CGPoint(x: 0.5, y: 0.4), hold: 0.3)
        rest(0.6)
        snap("C9.1", "\(language)-chart")
        note("C9.1", "Nothing on these screens is in another language", .review, "Look at the five \(name) frames: albums, guide, summary, duplicates and chart")
    }

    // MARK: - The import's capsule, with long words

    func test3_theCapsuleInGerman() throws {
        covers("C9.2")
        // Slow: each album takes over a second, so there's time to look at it.
        try open(isSlow: true, language: "de")
        try openGalleries()
        try tap(t("New Gallery"))
        try tap(t("Import from Phone"))
        try needScreen(t("Import Albums"))
        for album in [Pretend.home, Pretend.long, Pretend.trip] { try tapInList(album.name) }
        try tap(t("Import"))
        var texts: [String] = []
        _ = try time(upTo: 20) {
            if let capsule = try screen().first(where: { $0.label.contains("%") })?.label, texts.last != capsule {
                texts.append(capsule)
                snap("C9.2", "capsule-\(texts.count)")
            }
            return texts.count >= 3 || sees(t("%lld new galleries", 3))
        }
        note("C9.2", "In German, the text of the capsule fits, or it drops «Album X von N» and keeps the photos", texts.isEmpty ? .lost : .review,
             texts.isEmpty ? "The capsule never showed" : "Look at the frames. It says «\(texts[0])»")
    }
}
