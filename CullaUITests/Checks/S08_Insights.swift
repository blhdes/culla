//
//  S08_Insights.swift
//  CullaUITests
//
//  Section 8 of the list, what the trash says it frees (section 10, Part F),
//  and the total of the photos deleted (section 12).
//

import XCTest

final class S08_Insights: SandboxCase {
    private var line: XCUIElement { app.staticTexts["trash.frees"] }

    /// 14.5 in «Al borrar liberas 14,5 MB».
    private func megabytes(in text: String) -> Double? {
        guard let number = text.range(of: #"[\d.,]+(?=\s?MB)"#, options: .regularExpression) else { return nil }
        return Double(text[number].replacingOccurrences(of: ",", with: "."))
    }

    /// What the line of the trash says, once it's `expected`, or as it is after a few seconds.
    private func frees(_ expected: Double) -> Double? {
        var last: Double?
        _ = time(upTo: 5) {
            last = line.exists ? megabytes(in: line.label) : nil
            return last == expected
        }
        return last
    }

    private func figure(_ name: String) -> XCUIElement { app.descendants(matching: .any)["insights.\(name)"].firstMatch }

    /// «14,5 MB liberados». Nil if it isn't there.
    private func reclaimed() -> Double? {
        figure("reclaimed").waitForExistence(timeout: 5) ? megabytes(in: figure("reclaimed").label) : nil
    }

    // MARK: - What deleting frees

    func test1_whatDeletingFrees() throws {
        covers("C8.1", "C8.2", "C8.3", "C10.F.1", "C10.F.2", "C10.F.5")
        // The first five loose photos: 2.3, 2.6, 2.9, 3.2 and 3.5 MB.
        try open(trash: "5")
        try openTrash()
        let two = [gridPhoto(Pretend.looseDate(1)), gridPhoto(Pretend.looseDate(2))]
        var hasLine = false
        if #available(iOS 27, *) {
            hasLine = true
            let whole = frees(14.5)
            snap("C10.F.1", "trash")
            check("C10.F.1", "The trash says how much deleting frees", whole == 14.5, "It says \(whole ?? 0) MB, and the five weigh 14.5")
            for photo in two { try tap(photo, "a photo in the trash") }
            let some = frees(4.9)
            snap("C10.F.2", "two-selected")
            for photo in two { try tap(photo, "a photo in the trash") }
            let again = frees(14.5)
            check("C10.F.2", "With two selected it drops to those two, and goes back without them", some == 4.9 && again == 14.5,
                  "Two: \(some ?? 0) MB. None: \(again ?? 0) MB")
        } else {
            note("C10.F.1", "The trash says how much deleting frees", .skip, "Only on iOS 27")
            note("C10.F.2", "… and it changes with the selection", .skip, "Only on iOS 27")
        }

        for photo in two { try tap(photo, "a photo in the trash") }
        try tap(t("Delete (%lld)", 2))
        try answerDelete(true)
        guard try now(until: { $0.library.deleted.count == 2 }).library.deleted.count == 2 else { throw lost("The two photos weren't deleted") }
        rest(3)
        try tap(t("Done"))
        try openInsights()
        let first = reclaimed()
        check("C8.2", "Estadísticas opens, with the space freed", first != nil)
        check("C10.F.5", "… it has the same number the line said", first == 4.9, "\(first ?? 0) MB\(hasLine ? "" : ". The line is only on iOS 27")")
        snap("C8.1", "chart")
        note("C8.1", "The chart has seven days and the last one is today", .review, "Today is \(Date.now.formatted(.dateTime.weekday(.wide).locale(words.locale)))")
        try closeInsights()

        try openTrash()
        try tap(t("Delete All"))
        try answerDelete(true)
        guard try now(until: { $0.library.deleted.count == 5 }).library.deleted.count == 5 else { throw lost("The other three weren't deleted") }
        rest(3)
        try tap(t("Done"))
        try openInsights()
        let last = reclaimed()
        check("C8.3", "The space freed grows after deleting photos", last == 14.5, "\(first ?? 0) MB → \(last ?? 0) MB")
    }

    func test2_aBigTrash() throws {
        covers("C10.F.6")
        guard #available(iOS 27, *) else { return note("C10.F.6", "The line with a big trash", .skip, "Only on iOS 27") }
        // Slow: each photo's size takes as long to read as in a real library.
        try open(trash: "150", isSlow: true)
        try openTrash()
        let start = Date()
        let isThere = line.waitForExistence(timeout: 15)
        check("C10.F.6", "With 150 photos the line still shows within a second or two", seconds: isThere ? Date().timeIntervalSince(start) : nil, under: 2.5)
    }

    // MARK: - The total

    func test3_theTotal() throws {
        covers("C12.17")
        try open()

        // The end of a deck.
        try choose(album: "Amigos")
        try startDeck()
        for place in 2...3 {
            try dismissCard()
            try deck { $0.place == place }
        }
        try skipCard()
        guard find(t("No more photos"), within: 6) != nil else { throw lost("The deck didn't end") }
        try delete(2, from: "the end of a session", with: t("Delete %lld", 2), total: 2)
        try tap(t("Back to Calendar"))

        // The duplicates.
        try clearAlbum()
        try startSweep(from: Pretend.photo("rafaga", 1))
        for _ in 0..<3 {
            try tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Original") + ",")).firstMatch, "the photo to keep")
            rest(1)
        }
        try tap(t("Skip"))
        try delete(3, from: "the duplicates", with: t("Delete %lld", 3), total: 5)
        try tap(t("Done"))

        // The trash.
        try choose(mode: "Cullaing")
        try choose(album: "Bici")
        try startDeck()
        try dismissCard()
        try deck { $0.place == 2 }
        try leaveDeck()
        try openTrash()
        try delete(1, from: "the trash", with: t("Delete All"), total: 6)
        try tap(t("Done"))

        try openInsights()
        let row = try need(figure("deleted"), "the photos deleted").label
        check("C12.17", "… and Estadísticas has the same total", row.filter(\.isNumber) == "6", "«\(row)»")
    }

    // MARK: - After a few weeks

    func test4_afterSixWeeks() throws {
        covers("C8.4", "C8.5", "C8.6")
        let galleries = [Pretend.trip, Pretend.dog, Pretend.home, Pretend.long].map(\.id) + Pretend.small.prefix(3).map(\.id)
        try open(galleries: galleries, hasHistory: true)
        try waitForHome()
        try tap(preset("oldest"), "the first photo")
        _ = time(upTo: 5) { startDetails.contains("·") }
        let left = startDetails.components(separatedBy: "·").last?.filter(\.isNumber) ?? "?"
        try openInsights()
        let progress = try need(figure("progress"), "how much is done").label
        check("C8.4", "The big number says how much is done, with as many photos to go as Home", progress.contains("%") && progress.contains(left), "Home: \(left). Estadísticas: «\(progress)»")
        rest(1)
        snap("C8.6", "light")

        // Yesterday's bar: the sixth of the seven.
        let title = try need(app.staticTexts[t("Last 7 days")].firstMatch, "the last seven days").frame
        let summary = t("%lld photos reviewed", 72)
        check("C8.5", "The week adds up", sees(summary), "Expected: «\(summary)»")
        let bar = CGPoint(x: (20 + (screenSize.width - 40) * 5.5 / 7) / screenSize.width, y: (title.maxY + 110) / screenSize.height)
        spot(bar).tap()
        let yesterday = t("%lld sorted", 6) + ", " + t("%lld deleted", 2)
        check("C8.5", "Touching a bar says its photos", time(upTo: 3) { sees(yesterday) && !sees(summary) } != nil, "Expected: «\(yesterday)»")
        snap("C8.5", "yesterday")
        spot(bar).tap()
        check("C8.5", "… touching it again, the whole week", time(upTo: 3) { sees(summary) } != nil, "Expected: «\(summary)»")
        try drag(from: CGPoint(x: 0.3, y: bar.y), to: bar)
        check("C8.5", "… and sliding along the bars stops at the last one", time(upTo: 3) { sees(yesterday) } != nil, "Expected: «\(yesterday)»")

        // From the bars themselves: they mustn't keep the finger.
        try drag(from: CGPoint(x: 0.5, y: bar.y), to: CGPoint(x: 0.5, y: 0.2), hold: 0.3)
        rest(1)
        let scrolls = app.staticTexts[t("Last 7 days")].firstMatch
        check("C8.5", "The page also scrolls with the finger on the bars", !scrolls.isHittable || scrolls.frame.minY < title.minY - 100)
        let streak = try need(figure("streak"), "the streak").label
        check("C8.4", "… the streak is the one of the last days, with the best one beside it", streak.contains("6") && streak.hasSuffix(t("insights.bestStreak", 9)), "«\(streak)»")
        try tap(app.buttons.matching(NSPredicate(format: "label == %@", Pretend.trip.name)).firstMatch, "the cover of «\(Pretend.trip.name)»")
        check("C8.5", "… and touching a cover, how many it has", sees(Pretend.trip.name + ": ", within: 3))
        snap("C8.5", "a-cover")

        let looks: [(language: String, look: String, size: String?)] = [
            ("es", "dark", nil), ("de", "light", nil), ("ja", "dark", nil),
            ("es", "light", "XXXL"), ("de", "dark", "AccessibilityXXXL"),
        ]
        for (language, look, size) in looks {
            var settings = ["appColorScheme": look]
            settings["UIPreferredContentSizeCategoryName"] = size.map { "UICTContentSizeCategory" + $0 }
            try open(galleries: galleries, hasHistory: true, language: language, settings: settings)
            try openInsights()
            try need(figure("progress"), "how much is done")
            rest(1)
            let name = [language, look, size].compactMap(\.self).joined(separator: "-")
            snap("C8.6", "\(name)-top")
            for place in 1...(size == nil ? 1 : 3) {
                try drag(from: CGPoint(x: 0.5, y: 0.85), to: CGPoint(x: 0.5, y: 0.15), hold: 0.3)
                rest(0.6)
                snap("C8.6", "\(name)-\(place)")
            }
        }
        note("C8.6", "It looks as in the workshop, and nothing is cut off", .review, "Look at every frame")
    }

    /// Deletes what's marked on this screen, and reads the message: how many, and how many in all.
    private func delete(_ count: Int, from place: String, with button: String, total: Int) throws {
        try tap(button)
        try answerDelete(true)
        let texts = [t("%lld photos deleted", count), t("%lld cleaned up in total", total)]
        // The message lasts two and a half seconds.
        let isRight = try time(upTo: 5) {
            let labels = try screen().map(\.label)
            return texts.allSatisfy(labels.contains)
        } != nil
        check("C12.17", "Deleting from \(place) adds \(count) to the total", isRight, "«\(texts.joined(separator: " · "))»")
        rest(3)
    }
}
