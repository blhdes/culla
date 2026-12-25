//
//  S10_Clutter.swift
//  CullaUITests
//
//  Section 10 of the list, Parts Q and Q5: the label on photos that look like
//  clutter, and the deck that only has those.
//

import XCTest

final class S10_Clutter: SandboxCase {
    /// What each photo of the clutter day is, eight and the same eight again.
    /// The seventh is a video.
    private let kinds = [nil, "Screenshot", "Document", "Low quality", "Dirty lens", nil, nil, nil]
    private func label(of place: Int) -> String? { kinds[(place - 1) % 8].map { t($0) } }

    // MARK: - The label

    func test1_theLabels() throws {
        covers("C10.Q.1", "C10.Q.2", "C10.Q.3", "C10.Q.5", "C10.Q.6")
        try open(galleries: [Pretend.trip.id], day: Pretend.clutterDay)
        try startDeck()
        for place in 1...8 {
            try deck { $0.place == place }
            rest(1.5)   // Long enough for one that shouldn't come.
            let chip = try deck().chip ?? ""
            if let expected = label(of: place) {
                let id = place == 2 ? "C10.Q.1" : "C10.Q.2"
                snap(id, "label-\(place)")
                check(id, "Its label says «\(expected)»", chip.contains(expected), chip.isEmpty ? "No label" : "«\(chip)»")
            } else {
                snap("C10.Q.3", "no-label-\(place)")
                check("C10.Q.3", place == 7 ? "A video has no label" : "A photo that's fine has no label", chip.isEmpty, chip.isEmpty ? "" : "«\(chip)»")
            }
            switch place {
            case 2: try lookAtItsPlace()
            case 6:
                try undo()
                let back = try deck { $0.place == 5 }
                check("C10.Q.5", "Undo back to one with a label: it's there straight away", back.place == 5 && back.chip != nil)
                try skipCard()
                try deck { $0.place == 6 }
            case 7: check("C10.Q.3", "… the speaker button is there instead", app.buttons[t("Turn sound on")].exists || app.buttons[t("Turn sound off")].exists)
            default: break
            }
            if place < 8 { try skipCard() }
        }
    }

    private func lookAtItsPlace() throws {
        let everything = try screen()
        guard let chip = everything.first(where: { $0.identifier == "swipe.chip" })?.frame,
              let back = everything.first(where: { $0.identifier == "swipe.back" })?.frame else { throw lost("There's no label, or no back button") }
        check("C10.Q.1", "… at the top right, at the same height as the back button",
              abs(chip.midY - back.midY) < 4 && abs(screenSize.width - chip.maxX - back.minX) < 12,
              "Label: \(chip.integral). Back: \(back.integral)")
        // 45 points toward the galleries: almost all of the way, without dropping it.
        step = "holding a photo on its way to the galleries"
        try drag(from: CGPoint(x: 0.5, y: 0.5), by: CGVector(dx: 45, dy: 0), hold: 2)
        moment("C10.Q.6", "on-its-way", heldFor: 2)
        rest(0.5)
        try stayInFront()
        spot(CGPoint(x: 0.5, y: 0.5)).press(forDuration: 2.5)
        moment("C10.Q.6", "long-press", heldFor: 1.8)
        note("C10.Q.6", "The label hides on the way to the galleries, and with a long press", .review, "It mustn't be in either frame")
        rest(0.5)
    }

    func test2_quickly() throws {
        covers("C10.Q.4")
        try open(day: Pretend.clutterDay)
        try startDeck()
        var late: [Int] = [], wrong: [String] = []
        for place in 1...10 {
            let expected = label(of: place)
            let card = try deck(within: 2) { $0.place == place && (expected == nil || $0.chip != nil) }
            if let chip = card.chip, expected.map({ !chip.contains($0) }) ?? true { wrong.append("photo \(place): «\(chip)»") }
            if expected != nil, card.chip == nil { late.append(place) }
            try skipCard()
        }
        check("C10.Q.4", "Ten photos in a row: no label is on the wrong photo", wrong.isEmpty, wrong.joined(separator: ", "))
        check("C10.Q.4", "… and each one is there almost at once", late.isEmpty, late.isEmpty ? "" : "Later than 2 seconds: photos \(late)")
    }

    func test3_theSetting() throws {
        covers("C10.Q.7")
        try open(day: Pretend.clutterDay)
        try openSettings()
        let title = t("Flag clutter")
        let isOn = try reveal(app.switches[title].firstMatch, "«\(title)»").value as? String == "1"
        snap("C10.Q.7", "setting")
        check("C10.Q.7", "«\(title)» is on from the start", isOn)
        var chips: [String?] = []
        for _ in ["off", "on"] {
            try flip(title)
            try tap(t("Done"))
            try startDeck()
            try skipCard()
            try deck { $0.place == 2 }
            rest(1.5)
            chips.append(try deck().chip)
            try leaveDeck()
            // Home would go on from the second photo.
            try openCalendar()
            try tapDay(Pretend.day(2020, 6, 1))
            try tap(t("Done"))
            try openSettings()
        }
        check("C10.Q.7", "Off: no labels in the deck. On again: they come back", chips[0] == nil && chips[1] != nil,
              "Off: \(chips[0] ?? "none"). On: \(chips[1] ?? "none")")
    }

    // MARK: - The deck of clutter

    private var row: XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Clutter"))).firstMatch }

    func test4_withoutPro() throws {
        covers("C10.Q5.1")
        try open(settings: ["DeviceTestFreeUser": "YES"])
        try openAlbums()
        let label = try need(row, "the row «\(t("Clutter"))»", within: 15).label
        let favorites = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Favorites"))).firstMatch
        snap("C10.Q5.1", "without-pro")
        check("C10.Q5.1", "Without Pro, under «Favoritos» there's «Prescindibles» with its «Pro» badge",
              label.contains(t("Blurry or badly taken shots")) && label.contains("Pro") && favorites.exists && favorites.frame.minY < row.frame.minY, "«\(label)»")
    }

    func test5_fromStartToEnd() throws {
        covers("C10.Q5.2", "C10.Q5.4", "C10.Q5.5", "C10.Q5.6", "C10.Q5.11", "C10.Q5.12")
        try open(galleries: [Pretend.trip.id])
        try openAlbums()
        let hasBadge = try need(row, "the row «\(t("Clutter"))»", within: 15).label.contains("Pro")
        try pullSheetDown()
        try choose(album: t("Clutter"))
        let first = words.shortDate(Pretend.looseDate(1))
        let isAtFirst = time(upTo: 5) { startDetails == first } != nil
        let filter = app.buttons["home.albumFilter"].firstMatch.label
        snap("C10.Q5.2", "home")
        check("C10.Q5.2", "With Pro there's no badge, and it's picked straight away", !hasBadge && filter.contains(t("Clutter")), "«\(filter)»")
        check("C10.Q5.2", "… Home starts at the first photo, without a count: nobody knows it yet", startTitle == t("From the first photo") && isAtFirst, "«\(startTitle)», «\(startDetails)»")
        check("C10.Q5.2", "… and there's no «Conservar en el álbum / Sacar»", !sees(t("Keep in album")) && !sees(t("Move out")))

        try lookAtTheSearch()
        let cards = try goThroughIt()
        let kinds = Dictionary(grouping: cards.compactMap(\.chip)) { $0 }.map { "\($0.value.count) \($0.key)" }.sorted().joined(separator: ", ")
        check("C10.Q5.5", "Every photo is clutter and has its label, so there are no videos either", !cards.isEmpty && cards.allSatisfy { $0.chip != nil }, kinds)
        let readable = cards.filter { card in [t("Screenshot"), t("Document")].contains { card.chip?.contains($0) == true } }
        check("C10.Q5.5", "… and none is a screenshot or a document", !cards.isEmpty && readable.isEmpty, "\(readable.map(\.place))")
        if cards.count != 13 {
            note("C10.Q5.5", "… and they're the 13 of the pretend library", .review, "There were \(cards.count): on this iPhone, Vision sees some of the drawings in another way")
        }
        check("C10.Q5.6", "The counter has a «+» while it looks, and not on the last one", cards.first?.isGrowing == true && cards.last?.isGrowing == false,
              "First: «\(cards.first?.counter ?? "")». Last: «\(cards.last?.counter ?? "")»")
        check("C10.Q5.11", "At the end: «\(t("No clutter left"))»", sees(t("No clutter left")) && sees(t("No other photos from this date on look like clutter.")))
        rest(0.4)
        snap("C10.Q5.11", "the-end")

        try tap(t("Back to Calendar"))
        try clearAlbum()
        let isBack = sees(t("All Photos"))
        try startDeck()
        check("C10.Q5.12", "✕ goes back to «Todas las fotos», and the deck works as usual", try deck(until: { $0.place == 1 }).place == 1 && isBack)
    }

    /// The first bad one is the 25th photo, so there's a moment to see it look.
    private func lookAtTheSearch() throws {
        let start = Date()
        try tap(startButton, "the start button")
        step = "waiting for the first photo of Prescindibles"
        let words = t("%lld photos checked", 7).replacingOccurrences(of: "7", with: "")
        var isTold = false, counts: [Int] = []
        let first = try time(upTo: 60) {
            let everything = try screen()
            isTold = isTold || everything.contains { $0.label == t("Looking for clutter…") }
            if let count = everything.first(where: { $0.label.hasSuffix(words) }) { counts.append(Int(count.label.filter(\.isNumber)) ?? 0) }
            return everything.contains { $0.identifier == "swipe.counter" }
        }
        clip("C10.Q5.4", "looking", since: start)
        guard first != nil else { throw lost("Prescindibles never found anything") }
        let title = "While it looks: «Buscando fotos prescindibles…» and a count that goes up"
        if counts.isEmpty {
            note("C10.Q5.4", title, .review, "It was quicker than the robot: watch the piece of video")
        } else {
            check("C10.Q5.4", title, isTold && counts == counts.sorted(), "Counts seen: \(counts)")
        }
    }

    /// Skips every photo until there are no more, and returns what each one showed.
    private func goThroughIt() throws -> [Deck] {
        var cards: [Deck] = []
        while cards.count < 40 {
            let next = cards.count + 1
            var isOver = false
            _ = try time(upTo: 30) {
                isOver = sees(t("No clutter left"))
                return try isOver || deck().place == next
            }
            if isOver { break }
            var card = try deck(within: 3) { $0.place == next && $0.chip != nil }
            guard card.place == next else { throw lost("Photo \(next) of Prescindibles never came") }
            // Caught up with the search: it's the last one only once the search is over.
            if card.place == card.total, card.isGrowing {
                card = try deck(within: 10) { $0.place == next && $0.chip != nil && (!$0.isGrowing || $0.total > next) }
            }
            cards.append(card)
            try skipCard()
        }
        return cards
    }

    func test6_undoAndAgain() throws {
        covers("C10.Q5.8", "C10.Q5.10", "C10.Q.8")
        try open()
        try choose(album: t("Clutter"))
        try startDeck(within: 60)
        for place in 2...3 {
            try dismissCard()
            try deck(within: 20) { $0.place == place }
        }
        try undo()
        let back = try deck { $0.place == 2 }
        check("C10.Q5.8", "Undo brings the last one back, with its label", back.place == 2 && back.chip != nil)
        try leaveDeck()
        let trash = try need(app.buttons["home.trash"], "the trash button").value as? String
        check("C10.Q5.8", "… and the dismissed one is in the trash, as always", trash == t("%lld photos", 1), "«\(trash ?? "")»")

        let start = Date()
        try tap(startButton, "the start button")
        let isUp = counter.waitForExistence(timeout: 60)
        check("C10.Q5.10", "Opened again, what it checked before comes straight away", seconds: isUp ? Date().timeIntervalSince(start) : nil, under: 2.5)

        // Culla closed and opened: what it knew stays on the iPhone, saved every five seconds.
        try leaveDeck()
        rest(6)
        try open(nil)
        try choose(album: t("Clutter"))
        let again = Date()
        try tap(startButton, "the start button")
        let isKept = counter.waitForExistence(timeout: 60)
        check("C10.Q.8", "Closed and opened again: it doesn't have to look at them twice", seconds: isKept ? Date().timeIntervalSince(again) : nil, under: 2.5)
    }
}
