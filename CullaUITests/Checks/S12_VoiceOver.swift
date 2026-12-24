//
//  S12_VoiceOver.swift
//  CullaUITests
//
//  Section 12 of the list: what VoiceOver has to read, and the largest text.
//  VoiceOver itself stays off: the robot reads the same names it would say.
//

import XCTest

final class S12_VoiceOver: SandboxCase {

    /// Buttons on screen without a name, which VoiceOver only calls «botón».
    private func nameless() throws -> Int {
        let bounds = CGRect(origin: .zero, size: screenSize)
        let everything = try screen().filter { $0.frame.width > 1 && $0.frame.height > 1 && $0.frame.intersects(bounds) }
        return everything.count { seen in
            guard seen.type == .button, seen.label.isEmpty else { return false }
            // Or its name is on something inside it.
            return !everything.contains { !$0.label.isEmpty && seen.frame.insetBy(dx: -1, dy: -1).contains($0.frame) }
        }
    }

    // MARK: - The deck

    func test1_theDeck() throws {
        covers("C12.20")
        try open(galleries: [Pretend.trip.id], day: Pretend.shapesDay)
        try startDeck()
        let day = words.date(Pretend.day(2020, 7, 6))
        let photo = try deck { !$0.date.isEmpty }.date
        check("C12.20", "On the deck it reads the photo's date", photo.contains(day), "«\(photo)»")
        for place in 2...3 {
            try skipCard()
            try deck { $0.place == place }
        }
        let video = try deck().date
        check("C12.20", "… and whether it's a video", video.contains(t("Video")), "For a video it reads «\(video)»")
        let count = try nameless()
        check("C12.20", "… and every button has a name", count == 0, "\(count) without one")
        try leaveDeck()

        // The third loose photo is a favorite; the second isn't.
        try open(galleries: [Pretend.trip.id], day: Pretend.looseDay)
        try startDeck()
        var hearts: [Bool] = []
        for place in 2...3 {
            try skipCard()
            try deck { $0.place == place }
            rest(0.5)
            let year = try screen().filter { $0.label.contains("2016") && ($0.type == .image || $0.type == .button) }
            hearts.append(year.count >= 2 && year.allSatisfy { $0.value == t("voiceover.favourite") })
        }
        check("C12.20", "… and whether it's a favorite, on the photo and on its date", hearts == [false, true], "Not a favorite: \(hearts[0]). A favorite: \(hearts[1])")
        note("C12.20", "Sorting, dismissing, skipping and undoing from its actions menu", .review, "Only VoiceOver opens that menu: it's C4.29, by hand")
    }

    // MARK: - The trash

    func test2_theTrash() throws {
        covers("C12.21")
        try open(trash: "3")
        try openTrash()
        let photos = app.buttons.matching(identifier: "trash.photo")
        try need(photos.firstMatch, "the photos in the trash")
        let labels = photos.allElementsBoundByIndex.map(\.label)
        check("C12.21", "Every photo in the trash has a name", labels.count == 3 && labels.allSatisfy { $0.contains("2016") && $0.hasPrefix(t("Photo")) }, "«\(labels.first ?? "")»")
        let one = gridPhoto(Pretend.looseDate(2))
        let before = one.isSelected
        try tap(one, "a photo in the trash")
        check("C12.21", "… and says when it's selected", !before && time(upTo: 3) { one.isSelected } != nil)
        try tap(t("Delete (%lld)", 1))
        try answerDelete(true)
        let gone = try now { !$0.library.deleted.isEmpty }.library.deleted
        check("C12.21", "… and the selected one can be deleted with its button", gone == [Pretend.loose(2)], gone.joined(separator: ", "))
        let said = try now(until: { $0.senses.said.contains(self.t("%lld photos deleted", 1)) }).senses.said
        check("C12.21", "… and Culla says it out loud", said.contains(t("%lld photos deleted", 1)), "«\(said.last ?? "")»")
        let count = try nameless()
        check("C12.21", "… and every button has a name", count == 0, "\(count) without one")
    }

    // MARK: - Duplicates

    func test3_duplicates() throws {
        covers("C12.22")
        try open()
        try startSweep(from: Pretend.photo("rafaga", 1))
        rest(0.5)
        let names = try screen().filter { $0.type == .button }.map(\.label)
        let isNamed = ["Original", "Duplicate"].allSatisfy { word in names.contains { $0.hasPrefix(t(word) + ",") && $0.contains("10:00") } }
        check("C12.22", "Each photo of a pair says which one it is, and its time", isNamed, names.filter { $0.contains("10:00") }.joined(separator: " / "))
        let start = try now()
        try tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Original") + ",")).firstMatch, "the photo to keep")
        let next = t("%lld of %lld duplicates", 2, 4)
        let said = try now(until: { $0.senses.said(since: start.senses).contains(next) }).senses.said(since: start.senses)
        check("C12.22", "… keeping one goes to the next pair, and says so", said.contains(next), "«\(said.joined(separator: "», «"))»")
        let count = try nameless()
        check("C12.22", "… and every button has a name", count == 0, "\(count) without one")
    }

    // MARK: - Calendar and grids

    func test4_everyDayAndPhoto() throws {
        covers("C12.23")
        let day = Pretend.day(2020, 7, 6)
        try open(galleries: [Pretend.trip.id], day: Pretend.shapesDay)
        try openCalendar()
        rest(1)
        let days = try screen().filter { $0.type != .staticText && $0.label.range(of: #"^\p{L}+, \d+ .*\d{4}$"#, options: .regularExpression) != nil }
        check("C12.23", "Every day of the calendar has its date, and says how many photos it has",
              days.count >= 28 && days.contains { $0.value == t("%lld photos", 4) }, "\(days.count) days on screen, like «\(days.first?.label ?? "")»")
        var count = try nameless()

        try tap(app.buttons[t("Pick a Photo")], "the photo grid's button")
        try needScreen(t("Pick a Photo"))
        rest(1)
        let video = gridPhoto(day.addingTimeInterval(2 * 300))
        check("C12.23", "Every photo of the calendar's grid has its date, and the videos say so",
              gridPhoto(day).exists && video.exists && video.label.hasPrefix(t("Video")), video.exists ? "«\(video.label)»" : "")
        count += try nameless()
        try tap(t("Cancel"))
        try tap(t("Done"))

        try openGalleries()
        try openGallery(Pretend.trip.name)
        rest(1)
        let photos = try gridTiles()
        count += try nameless()
        check("C12.23", "Every photo of a gallery has its date", photos.count >= 9, "\(photos.count) photos with a name on screen")
        check("C12.23", "… and no button on these screens is without a name", count == 0, "\(count) without one")
    }

    // MARK: - The largest text

    func test5_theLargestText() throws {
        covers("C12.24")
        try open(galleries: [Pretend.trip.id, Pretend.dog.id], trash: "4", day: Pretend.looseDay,
                 settings: ["UIPreferredContentSizeCategoryName": "UICTContentSizeCategoryAccessibilityXXXL"])
        try waitForHome()
        rest(1)
        try look(at: "Inicio", "home")
        try startDeck()
        rest(1)
        try look(at: "la baraja", "deck")
        try leaveDeck()
        try openTrash()
        rest(1)
        try look(at: "Fotos descartadas", "trash")
        try tap(t("Done"))
        try openSettings()
        rest(1)
        try look(at: "Ajustes", "settings")
        try drag(from: CGPoint(x: 0.5, y: 0.8), to: CGPoint(x: 0.5, y: 0.3), hold: 0.3)
        rest(0.6)
        snap("C12.24", "settings-further-down")
        note("C12.24", "With the largest text, nothing important is cut off", .review, "Look at the five frames")
    }

    private func look(at place: String, _ name: String) throws {
        try stayInFront()
        snap("C12.24", name)
        audit("C12.24", "Texts that iOS sees cut off in \(place)", [.textClipped])
    }
}
