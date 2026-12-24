//
//  S03_Home.swift
//  CullaUITests
//
//  Section 3 of the list: Home, the calendar and This Day. And the photo wall
//  behind Home (section 10, «Fix»).
//

import XCTest

final class S03_Home: SandboxCase {

    // MARK: - The calendar

    func test1_theCalendar() throws {
        covers("C3.1", "C3.2", "C3.3", "C3.4")
        try open()
        try waitForHome()
        try openCalendar()
        // «LUN», «MAR»…, left to right.
        let first = try need(app.staticTexts["LUN"], "the weekdays").frame
        let weekdays = try screen().filter { $0.type == .staticText && abs($0.frame.midY - first.midY) < 4 }
            .sorted { $0.frame.minX < $1.frame.minX }.map(\.label)
        check("C3.1", "Weeks start on Monday", weekdays == ["LUN", "MAR", "MIÉ", "JUE", "VIE", "SÁB", "DOM"], weekdays.joined(separator: " "))
        // And each day is under its own weekday.
        let sunday = try screen().filter { $0.type != .staticText && $0.label.hasPrefix("domingo") }.map(\.frame.midX)
        check("C3.1", "… and Sundays are in the last column", !sunday.isEmpty && sunday.allSatisfy { $0 > screenSize.width * 6 / 7 }, "\(sunday.count) Sundays on screen")
        rest(1)
        snap("C3.3", "just-opened")
        note("C3.3", "After the tour the calendar fills in, newest months first", .review, "Look at «just-opened»")

        for _ in 0..<6 { app.swipeDown(velocity: .fast) }
        rest(1.5)
        snap("C3.2", "after-scrolling-fast")
        note("C3.2", "Scrolling fast leaves no grey tiles", .review, "Look at «after-scrolling-fast»")
        try tap(t("Done"))

        // A session started right away moves on at once.
        try startDeck()
        try skipCard()
        check("C3.3", "… and a session started right away answers at once", try deck(until: { $0.place == 2 }).place == 2)

        // Closed and opened again: the thumbnails are kept.
        try open(nil)
        try waitForHome()
        rest(1)
        let start = Date()
        try openCalendar()
        let seconds = Date().timeIntervalSince(start)
        rest(0.4)
        snap("C3.4", "opened-again")
        check("C3.4", "After closing and opening Culla the calendar is still fast", seconds: seconds, under: 2.5)
    }

    func test2_whereASessionStarts() throws {
        covers("C3.5")
        // The wheel is on a day without photos; the fair is on the 6th.
        let fair = Pretend.day(2020, 4, 6)
        try open(day: "2020-04-10")
        try openCalendar()
        try tapDay(fair)
        try tap(t("Done"))
        try startDeck()
        var card = try deck { !$0.date.isEmpty }
        check("C3.5", "A session starts with the first photo of the day picked", card.date == words.date(fair), "Card: \(card.date)")
        let whole = card.total
        try leaveDeck()

        // From a photo of the grid: the third one of that day leaves two behind.
        try openCalendar()
        try tap(app.buttons[t("Pick a Photo")], "the photo grid's button")
        try needScreen(t("Pick a Photo"))
        rest(1.5)
        snap("C3.5", "grid")
        try tap(gridPhoto(fair.addingTimeInterval(2 * 120)), "the third photo of that day")
        try waitForHome()
        try startDeck()
        card = try deck { $0.total != 0 }
        check("C3.5", "… and from a photo of the grid it starts at that photo", card.total == whole - 2, "From the day: \(whole) photos. From its third photo: \(card.total)")
    }

    private func tapDay(_ date: Date) throws {
        let name = date.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(words.locale))
        try tap(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch, "«\(name)»")
    }

    // MARK: - Home itself

    func test3_theWallStopsUnderASheet() throws {
        covers("C3.6", "C3.10", "C10.Fix.4")
        // The wall is off from the start: here it's on, sharp and with only the favorites.
        try open(settings: ["dynamicBackgroundMode": "favourites", "backgroundBlur": "0"])
        try waitForHome()
        rest(4)
        snap("C10.Fix.4", "favourites")
        note("C10.Fix.4", "With the background on «Favoritos», only favorites", .review, "Every pretend favorite is a landscape, and none is a screenshot or a receipt. Look at «favourites»")
        check("C3.6", "The photos behind Home move", hasMoved(since: wall(), after: 2))
        let start = Date()
        try openSettings()
        rest(3)
        snap("C3.6", "under-a-sheet")
        clip("C3.6", "under-a-sheet", since: start)
        try tap(t("Done"))
        try waitForHome()
        rest(1)
        check("C3.6", "… and again after opening and closing a sheet", hasMoved(since: wall(), after: 2))
        note("C3.6", "… and stop while the sheet is over them", .review, "Watch the piece of video: the strip above Settings")

        try open(trash: "3")
        try waitForHome()
        rest(1)
        snap("C3.10", "home")
        try choose(mode: t("Duplicates"))
        rest(0.6)
        snap("C3.10", "duplicates")
        try choose(mode: t("This Day"))
        rest(0.6)
        snap("C3.10", "this-day")
        note("C3.10", "Home's buttons, the album filter and the duplicates entry look as before", .review, "Look at the three frames")
    }

    /// The colours of a few spots of the wall, away from the controls.
    private func wall() -> [[Int]] {
        let picture = picture(), size = screenSize
        return (1...6).map { picture.color(at: CGPoint(x: size.width * CGFloat($0) / 7, y: size.height * 0.18)) }
    }

    private func hasMoved(since before: [[Int]], after seconds: TimeInterval) -> Bool {
        rest(seconds)
        return zip(before, wall()).contains { difference($0, $1) > 15 }
    }

    func test4_thisDay() throws {
        covers("C3.8", "C3.9")
        // «Perro» is imported, and one of its photos is from this same day last year.
        try open(galleries: [Pretend.dog.id])
        try choose(mode: t("This Day"))
        let today = Date.now.formatted(.dateTime.day().month(.wide).locale(words.locale))
        check("C3.8", "«Este día» shows today's date", sees(today, within: 3), "Looked for «\(today)»")
        check("C3.9", "… and says it includes the photos already sorted", sees(t("Photos already sorted into galleries also appear here.")))
        try startDeck()
        let before = try deck { $0.total != 0 }
        check("C3.9", "… from the whole library, the imported ones too", before.total >= 3, "\(before.total) photos of this day in past years")

        // Sorted by hand and opened again, it's still there.
        try sortCard(of: 1)
        try deck { $0.place == 2 }
        try leaveDeck()
        try choose(mode: t("This Day"))
        try startDeck()
        let after = try deck { $0.total != 0 }
        check("C3.9", "… and a photo sorted by hand is still there next time", after.total == before.total, "\(before.total) before, \(after.total) after")
    }

    // MARK: - The wall with each album

    func test5_theWallWithEachAlbum() throws {
        covers("C10.Fix.1", "C10.Fix.2", "C10.Fix.3", "C10.Q5.3")
        try open(settings: ["dynamicBackgroundMode": "gallery", "backgroundBlur": "0"])
        for (id, album, name) in [
            ("C10.Fix.1", t("Favorites"), "favorites"), ("C10.Fix.2", t("From the very first photo"), "first-photo"),
            ("C10.Fix.3", t("Clutter"), "clutter"), ("C10.Fix.3", Pretend.trip.name, "an-album"),
        ] {
            try choose(album: album)
            rest(3)
            snap(id, "wall-\(name)")
            // An empty wall is all one colour.
            let colors = wall()
            let isFull = colors.contains { difference($0, colors[0]) > 20 }
            check(id, "With «\(album)», the wall behind Home shows photos", isFull)
            if name == "clutter" { check("C10.Q5.3", "With «\(album)», the wall behind Home shows photos", isFull) }
            try clearAlbum()
            check(id, "… and ✕ goes back to «Todas las fotos»", sees(t("All Photos")))
        }
        rest(2)
        snap("C10.Fix.3", "wall-all")
    }
}
