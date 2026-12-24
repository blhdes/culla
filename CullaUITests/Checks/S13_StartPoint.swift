//
//  S13_StartPoint.swift
//  CullaUITests
//
//  Section 13 of the list: where a session starts, on the new Home.
//

import XCTest

final class S13_StartPoint: SandboxCase {
    /// «4 ene 2016 · quedan 482».
    private func details(_ date: Date, left: Int) -> String {
        words.shortDate(date) + " · " + t("%lld to go", left)
    }

    private func month(_ year: Int, _ month: Int) -> String {
        t("start.fromMonth", Pretend.day(year, month, 1).formatted(.dateTime.month(.wide).year().locale(words.locale)))
    }

    // MARK: - Where you left off

    func test1_whereYouLeftOff() throws {
        covers("C13.1", "C13.2")
        try open()
        try waitForHome()
        let isCounted = time(upTo: 5) { startDetails.contains("·") }
        check("C13.1", "The count is there soon after Home", seconds: isCounted, under: 3)
        let first = startDetails
        check("C13.1", "The first time, Home starts at the first photo, and that's the only shortcut",
              startTitle == t("From the first photo") && preset("oldest").isSelected && !preset("resume").exists && !preset("newPhotos").exists, "«\(startTitle)»")
        try startDeck()
        let whole = try deck { $0.total != 0 }.total
        check("C13.1", "… with as many photos to go as its deck has", first == details(Pretend.looseDate(1), left: whole), "Home: «\(first)». The deck: \(whole)")
        for place in 2...4 {
            try skipCard()
            try deck { $0.place == place }
        }
        try leaveDeck()

        let place = details(Pretend.looseDate(4), left: whole - 3)
        let isBack = time(upTo: 5) { startDetails == place } != nil
        check("C13.2", "After three photos, Home says «\(t("Where you left off"))», with the date of the fourth and three fewer to go",
              isBack && startTitle == t("Where you left off") && preset("resume").isSelected, "«\(startTitle)», «\(startDetails)»")
        rest(0.6)
        snap("C13.2", "left-off")

        try open(nil)
        try waitForHome()
        check("C13.2", "… also after closing Culla", time(upTo: 5) { startDetails == place } != nil, "«\(startDetails)»")
        try startDeck()
        let card = try deck { !$0.date.isEmpty }
        check("C13.2", "… and the session goes on with that very photo", card.date == words.date(Pretend.looseDate(4)) && card.total == whole - 3, "\(card.date), \(card.total) photos")
    }

    // MARK: - New photos

    func test2_newPhotos() throws {
        covers("C13.3")
        try open(day: Pretend.looseDay, away: "take 2")
        try startDeck()
        try skipCard()
        try deck { $0.place == 2 }
        try leaveDeck()
        let place = time(upTo: 5) { startDetails.contains("·") } != nil ? startDetails : ""
        check("C13.3", "Right after a session nothing is new", !preset("newPhotos").exists)

        // Two photos are taken with the camera.
        try leaveAndComeBack()
        let chip = preset("newPhotos")
        let isThere = time(upTo: 8) { chip.exists } != nil
        check("C13.3", "Two photos taken later: «\(t("start.chip.new"))» shows up with a 2", isThere && chip.label.contains("2"), isThere ? "«\(chip.label)»" : "It never did")
        guard isThere else { return }
        check("C13.3", "… without moving what was picked", startTitle == t("Where you left off"), "«\(startTitle)»")
        try tap(chip, "«\(t("start.chip.new"))»")
        rest(0.6)
        snap("C13.3", "new")
        check("C13.3", "… and picking it counts only those two", startTitle == t("New since last time") && startDetails.hasSuffix(t("%lld to go", 2)), "«\(startTitle)», «\(startDetails)»")
        try startDeck()
        let total = try deck { $0.total != 0 }.total
        check("C13.3", "… and so does the session", total == 2, "\(total) photos")
        try skipCard()
        try deck { $0.place == 2 }
        try skipCard()
        rest(0.6)
        try leaveDeck()
        let isKept = time(upTo: 5) { startTitle == self.t("Where you left off") && startDetails.hasPrefix(place.components(separatedBy: " · ")[0]) } != nil
        check("C13.3", "Once seen they aren't new any more, and the old place wasn't lost", isKept && !preset("newPhotos").exists, "Before: «\(place)». Now: «\(startTitle)», «\(startDetails)»")
    }

    func test7_newPhotosAfterClosing() throws {
        covers("C13.11")
        func newOnes(_ count: Int, _ what: String) throws {
            try waitForHome()
            let chip = preset("newPhotos")
            let isThere = time(upTo: 8) { chip.exists && chip.label.contains("\(count)") } != nil
            check("C13.11", what, isThere, chip.exists ? "«\(chip.label)»" : "They never showed up")
        }
        // Only opened, without starting any session.
        try open()
        try waitForHome()
        guard time(upTo: 8, until: { startDetails.contains("·") }) != nil else { throw lost("Home never counted its photos") }
        try open(nil, closed: "take 2")
        try newOnes(2, "Two photos taken with Culla closed, after only opening it, are new")
        rest(0.6)
        snap("C13.11", "new-after-closing")

        // Closed with the deck open: nobody goes back to Home with the arrow.
        try startDeck()
        try open(nil, closed: "take 1")
        try newOnes(3, "… and one more, after closing it with the deck open, joins them")
    }

    // MARK: - The timeline and the calendar

    func test3_monthsAndDays() throws {
        covers("C13.4", "C13.5")
        try open()
        try need(timeline, "the timeline")
        // Twenty bars to the right of January 2016. Each one takes 7.25 points.
        timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 20 * 7.25, dy: 0)).tap()
        let isThere = time(upTo: 3) { startTitle == month(2017, 9) } != nil
        rest(0.6)
        snap("C13.4", "tapped")
        check("C13.4", "Tapping a bar goes to its month", isThere, "«\(startTitle)»")
        let count = startDetails
        try startDeck()
        let card = try deck { !$0.date.isEmpty && $0.total != 0 }
        let first = (1...280).map(Pretend.looseDate).first { $0 >= Pretend.day(2017, 9, 1, 0) } ?? .distantPast
        check("C13.4", "… and the session starts with that month's first photo", card.date == words.date(first), "\(card.date)")
        check("C13.4", "… with as many as Home said", count == t("%lld photos from here", card.total), "Home: «\(count)». The deck: \(card.total)")
        try leaveDeck()

        // Slowly, 29 points: four months.
        try need(timeline, "the timeline")
        let before = try now().senses
        let start = Date()
        let middle = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -29, dy: 0)), withVelocity: 60, thenHoldForDuration: 0.4)
        rest(0.6)
        clip("C13.4", "dragging", since: start)
        let felt = try now().senses.felt(since: before).count
        check("C13.4", "Dragging it moves month by month", [month(2016, 4), month(2016, 5), month(2016, 6)].contains(startTitle), "«\(startTitle)»")
        check("C13.4", "… with a touch of vibration for each one", (3...6).contains(felt), "\(felt) vibrations")

        try openCalendar()
        try tap(t("Done"))
        check("C13.5", "Opening the calendar and closing it changes nothing", [month(2016, 4), month(2016, 5), month(2016, 6)].contains(startTitle), "«\(startTitle)»")
        try tap(app.buttons["home.startTitle"], "the title")
        try needScreen(t("Pick a Date"))
        try tap(app.descendants(matching: .any).matching(NSPredicate(format: "value == %@", t("%lld photos", 1))).firstMatch, "a day with one photo")
        try tap(t("Done"))
        rest(0.6)
        snap("C13.5", "a-day")
        let day = (1...280).map(Pretend.looseDate).first { startTitle == t("start.fromDay", words.shortDate($0)) }
        check("C13.5", "Tapping the title opens the calendar too, and the day picked there is the start", day != nil, "«\(startTitle)»")
        guard let day else { return }
        try startDeck()
        let date = try deck { !$0.date.isEmpty }.date
        check("C13.5", "… and the session starts on that day", date == words.date(day), date)
    }

    // MARK: - Each album has its own

    func test4_eachAlbum() throws {
        covers("C13.6")
        try open(day: "2020-04-06")
        try waitForHome()
        _ = time(upTo: 5) { startDetails.contains("·") }
        let whole = startDetails
        try choose(album: Pretend.trip.name)
        let trip = details(Pretend.day(2021, 5, 3), left: Pretend.trip.count)
        check("C13.6", "In an album nobody has been in, it starts at its first photo", time(upTo: 5) { startDetails == trip } != nil && startTitle == t("From the first photo"), "«\(startTitle)», «\(startDetails)»")
        try startDeck()
        try skipCard()
        try deck { $0.place == 2 }
        try leaveDeck()
        let left = t("%lld to go", Pretend.trip.count - 1)
        check("C13.6", "… and after a session in it, where it was left", time(upTo: 5) { startDetails.hasSuffix(left) } != nil && startTitle == t("Where you left off"), "«\(startTitle)», «\(startDetails)»")
        rest(0.6)
        snap("C13.6", "an-album")
        try clearAlbum()
        check("C13.6", "Without the album, the place in the whole library is still the same", time(upTo: 5) { startDetails == whole } != nil, "Before: «\(whole)». Now: «\(startDetails)»")
    }

    // MARK: - How it looks

    func test5_everyLanguage() throws {
        covers("C13.7")
        for (language, look) in [("es", "light"), ("es", "dark"), ("en", "dark"), ("de", "light"), ("fr", "dark"), ("it", "light"), ("ja", "dark"), ("pt-BR", "light"), ("zh-Hans", "dark")] {
            try open(day: Pretend.fairDay, away: "take 2", language: language, settings: ["appColorScheme": look])
            try startDeck()
            try leaveDeck()
            try leaveAndComeBack()
            try need(preset("newPhotos"), "the new photos", within: 8)
            try setTimer(minutes: 5)
            rest(0.8)
            snap("C13.7", "\(language)-\(look)-left-off")
            try tap(preset("newPhotos"), "the new photos")
            rest(0.6)
            snap("C13.7", "\(language)-\(look)-new")
            try apart(language)
        }
        note("C13.7", "In every language, nothing is cut off or over a button", .review, "Look at the two frames of each one")
    }

    func test6_theLargestText() throws {
        covers("C13.8")
        for size in ["UICTContentSizeCategoryXXXL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            for language in ["es", "de"] {
                try open(day: Pretend.fairDay, away: "take 2", language: language, settings: ["UIPreferredContentSizeCategoryName": size])
                try startDeck()
                try leaveDeck()
                try leaveAndComeBack()
                try need(preset("newPhotos"), "the new photos", within: 8)
                rest(0.8)
                snap("C13.8", "\(language)-\(size.suffix(18))")
                try apart(language)
            }
        }
        note("C13.8", "With large text, nothing is cut off or over a button", .review, "Look at the four frames")
    }

    /// Nothing of Home's middle may touch what's under it, or another piece.
    private func apart(_ language: String) throws {
        let names = ["the title", "the count", "the shortcuts", "the timeline", "the album", "the start button"]
        let pieces = [app.buttons["home.startTitle"], app.staticTexts["home.startDetails"], preset("resume"), timeline, app.buttons["home.albumFilter"], startButton]
        let frames = pieces.map(\.firstMatch.frame)
        let touching = zip(names, frames).enumerated().dropFirst().filter { frames[$0.offset - 1].maxY > $0.element.1.minY + 1 }.map(\.element.0)
        let bounds = CGRect(origin: .zero, size: screenSize)
        let outside = zip(names, frames).filter { !bounds.contains($0.1) }.map(\.0)
        check("C13.7", "In «\(language)», each piece of Home is in its own place", touching.isEmpty && outside.isEmpty,
              "Over the one above: \(touching.joined(separator: ", ")). Off the screen: \(outside.joined(separator: ", "))")
    }
}
