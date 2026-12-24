//
//  S04_Panel.swift
//  CullaUITests
//
//  Section 4 of the list, second half: the galleries panel, on both sides.
//  What only shows with a finger on the screen is cut out of the recording.
//

import XCTest

final class S04_Panel: SandboxCase {
    /// Nine galleries with photos, and one with none.
    private let nineAndEmpty = Pretend.ten.dropLast().map(\.id) + [Pretend.empty.id]

    /// Moves the finger toward the galleries and holds it there, without
    /// letting go for two seconds. `points` past 50 drops the photo.
    private func hold(_ points: CGFloat, from start: CGPoint, _ id: String, _ name: String) throws {
        step = "holding a photo over the galleries"
        try drag(from: start, by: CGVector(dx: points, dy: 0), speed: 500, hold: 2)
        moment(id, name, heldFor: 2)
        rest(0.5)
    }

    // MARK: - How it looks

    func test1_howItLooks() throws {
        covers("C4.12", "C4.13", "C4.14", "C4.15", "C4.24", "C4.25")
        for (look, name) in [(["appColorScheme": "light"], "light"), (["appColorScheme": "dark"], "dark"),
                             (["appColorScheme": "light", "sidebarTintMode": "accent"], "accent-light"),
                             (["appColorScheme": "dark", "sidebarTintMode": "accent"], "accent-dark")] {
            try open(galleries: nineAndEmpty, day: Pretend.looseDay, settings: look)
            try startDeck()
            rest(0.5)
            snap("C4.12", "at-rest-\(name)")
            // Halfway, over the fourth row: half coloured, and letting go does nothing.
            try hold(40, from: CGPoint(x: 0.55, y: 0.35), "C4.25", "almost-\(name)")
            check("C4.25", "In \(name), letting go of a half-coloured row does nothing", try deck().place == 1)
            // Further, one gallery after another: solid, and it drops.
            for row in name.hasPrefix("accent") ? [2, 9] : [2, 5, 8, 10] {
                let place = try deck().place
                try sortCard(into: row, of: 10, hold: 2)
                moment("C4.25", "ready-\(name)-row-\(row)", heldFor: 2)
                check("C4.25", "In \(name), the solid row \(row) takes the photo", try deck { $0.place == place + 1 }.place == place + 1)
            }
            // A finger that stays put.
            step = "holding a finger still"
            try stayInFront()
            spot(CGPoint(x: 0.4, y: 0.5)).press(forDuration: 2.5)
            moment("C4.15", "long-press-\(name)", heldFor: 1.8)
            rest(0.5)
        }
        note("C4.12", "At rest nothing shows over the photo, and open it takes 80 % of the width", .review, "Look at «at-rest» and «almost»")
        note("C4.13", "Each row has its cover, and the empty gallery its icon", .review, "Row 10 of the frames, «Sin fotos», is the empty one")
        note("C4.14", "The other names can be read, in light and dark", .review, "Look at «almost-light» and «almost-dark»")
        note("C4.15", "Colours per gallery, «Acento», and a long press, as before", .review, "Look at «accent» and «long-press»")
        note("C4.24", "The pill floats above the finger, with cover and name", .review, "Row 2 is right under the Dynamic Island: the pill goes no higher")
        note("C4.25", "Half coloured, then solid, and the text can be read on both", .review, "Yellow and green in «ready-dark» are the hard ones")
    }

    // MARK: - Where each gesture starts to count

    func test2_fiftyAndSeventyPoints() throws {
        covers("C4.20", "C4.21", "C4.22", "C4.23")
        try open(galleries: [Pretend.trip.id], day: Pretend.looseDay)
        try startDeck()
        let middle = CGPoint(x: 0.55, y: 0.5)
        // Slow and with a stop at the end, so only the distance counts.
        try drag(from: middle, by: CGVector(dx: 40, dy: 0))
        rest(0.4)
        let stays = try deck().place == 1
        try drag(from: middle, by: CGVector(dx: 60, dy: 0))
        check("C4.20", "Toward the galleries: 40 points don't drop the photo, 60 do", try stays && deck { $0.place == 2 }.place == 2)
        try drag(from: middle, by: CGVector(dx: -60, dy: 0))
        rest(0.4)
        let staysToo = try deck().place == 2
        try drag(from: middle, by: CGVector(dx: -80, dy: 0))
        check("C4.20", "The other way: 60 points don't dismiss it, 80 do", try staysToo && deck { $0.place == 3 }.place == 3)
        try skipCard()
        guard try isUp(4) else { throw lost("Skipping a photo didn't bring the next one") }

        try drag(from: middle, by: CGVector(dx: 0, dy: -60))
        rest(0.6)
        let isPlain = try !deck().hasHeart
        try drag(from: middle, by: CGVector(dx: 0, dy: -80))
        check("C4.20", "Up: 60 points don't give a heart, 80 do", try isPlain && deck(until: \.hasHeart).hasHeart)
        let title = app.staticTexts["sandbox.share.title"]
        try drag(from: middle, by: CGVector(dx: 0, dy: 60))
        rest(1)
        let isClosed = !title.exists
        try drag(from: middle, by: CGVector(dx: 0, dy: 80))
        check("C4.20", "Down: 60 points don't share, 80 do", isClosed && title.waitForExistence(timeout: 5))
        try tap(app.buttons["sandbox.share.close"], "«Cerrar»")

        // Up and down, not quite straight.
        try drag(from: middle, by: CGVector(dx: 25, dy: -110))
        check("C4.21", "Up with a slight drift to the galleries still counts as up", try deck { !$0.hasHeart }.hasHeart == false && deck().place == 4, "It takes the heart away again")
        try drag(from: middle, by: CGVector(dx: 25, dy: 110))
        check("C4.21", "… and down as down", title.waitForExistence(timeout: 5))
        if title.exists { try tap(app.buttons["sandbox.share.close"], "«Cerrar»") }

        // From where a thumb rests: 40 points from the edge there's no room for 50.
        let nearTheEdge = CGPoint(x: 1 - 40 / screenSize.width, y: 0.5)
        try drag(from: nearTheEdge, by: CGVector(dx: 36, dy: 0), speed: 60)
        check("C4.22", "A slow drag from next to the edge still drops the photo", try deck { $0.place == 5 }.place == 5)
        let place = try deck().place
        try drag(from: middle, by: CGVector(dx: 45, dy: 0), speed: 1_500, hold: 0)
        let isFlicked = try deck(within: 2) { $0.place == place + 1 }.place == place + 1
        note("C4.22", "… and a quick flick too", isFlicked ? .pass : .review, isFlicked ? "" : "The robot's flick didn't count. It isn't quite like a finger's: try one by hand")
        try leaveDeck()

        // What the iPhone is asked to do with its vibrator. Feeling it is for a hand.
        try open(galleries: Pretend.small.prefix(4).map(\.id), day: Pretend.looseDay)
        try startDeck()
        let before = try now()
        try drag(from: CGPoint(x: 0.25, y: 0.1), to: CGPoint(x: 0.85, y: 0.9), speed: 300, hold: 1)
        let felt = try now(until: { $0.senses.felt(since: before.senses).contains("medium") }).senses.felt(since: before.senses)
        check("C4.23", "A tick per gallery under the finger, and one firmer tap when it's ready to drop",
              felt.filter { $0 == "tick" }.count == 4 && felt.filter { $0 == "rigid" }.count == 1, "Down across 4 galleries: \(felt.joined(separator: ", ")). How it feels is for a hand")
    }

    // MARK: - The other side

    func test3_onTheLeft() throws {
        covers("C4.18", "C4.19")
        for (side, name) in [(PanelSide.right, "right"), (.left, "left")] {
            try open(galleries: Pretend.ten.map(\.id), day: Pretend.looseDay, settings: ["swipePanelEdge": name])
            try startDeck()
            let before = try now()
            try sortCard(into: 1, of: 10, side: side, hold: 2)
            moment("C4.19", "first-row-\(name)", heldFor: 2)
            try deck { $0.place == 2 }
            try sortCard(into: 10, of: 10, side: side, hold: 2)
            moment("C4.19", "last-row-\(name)", heldFor: 2)
            try deck { $0.place == 3 }
            let arrow = side == .right ? "→" : "←"
            let said = try now().senses.said(since: before.senses)
            check("C4.19", "On the \(name), the first and the last of 10 galleries can be hit",
                  said == ["\(arrow) \(Pretend.ten[0].name)", "\(arrow) \(Pretend.ten[9].name)"], "«\(said.joined(separator: "», «"))»")
            step = "holding a finger still"
            try stayInFront()
            spot(CGPoint(x: 0.5, y: 0.5)).press(forDuration: 2.5)
            moment("C4.19", "long-press-\(name)", heldFor: 1.8)
            guard side == .left else { continue }

            check("C4.18", "On the left, dragging left sorts", try deck().place == 3)
            try skipCard()   // The third one is a favorite already.
            try deck { $0.place == 4 }
            try favoriteCard()
            check("C4.18", "… up still gives a heart", try deck(until: \.hasHeart).hasHeart)
            try shareCard()
            check("C4.18", "… down still shares", app.staticTexts["sandbox.share.title"].waitForExistence(timeout: 5))
            try tap(app.buttons["sandbox.share.close"], "«Cerrar»")
            try dismissCard(side: .left, hold: 2)
            moment("C4.18", "dismissing-to-the-right", heldFor: 2)
            check("C4.18", "… and dragging right dismisses", try deck { $0.place == 5 }.place == 5 && sees(t("Delete %lld", 1)))
        }
        note("C4.19", "A long press shows the panel on its own side", .review, "Look at both «long-press»")
    }

    // MARK: - The photo beside the panel

    func test4_thePhotoMakesRoom() throws {
        covers("C4.26")
        try open(galleries: Pretend.small.prefix(4).map(\.id), day: Pretend.shapesDay)
        try startDeck()
        for (place, shape) in ["upright", "on-its-side", "upright-video", "video-on-its-side"].enumerated() {
            try deck { $0.place == place + 1 }
            rest(1)
            try sortCard(into: 2, of: 4, hold: 2)
            moment("C4.26", shape, heldFor: 2)
        }
        note("C4.26", "The photo shrinks into the free strip and stays in sight", .review, "Four shapes, a zoomed one and a long press")

        try open(galleries: Pretend.small.prefix(4).map(\.id), day: Pretend.shapesDay)
        try startDeck()
        try stayInFront()
        app.pinch(withScale: 2.5, velocity: 2)
        rest(0.6)
        snap("C4.26", "zoomed")
        try sortCard(into: 2, of: 4, hold: 2)
        moment("C4.26", "zoomed-beside-the-panel", heldFor: 2)
        try deck { $0.place == 2 }
        spot(CGPoint(x: 0.5, y: 0.5)).press(forDuration: 2.5)
        moment("C4.26", "long-press", heldFor: 1.8)
    }

    // MARK: - Galleries that already have the photo

    func test5_alreadyThere() throws {
        covers("C4.27")
        try open(galleries: [Pretend.dog.id] + Pretend.small.prefix(3).map(\.id))
        try choose(album: Pretend.dog.name)
        try startDeck()
        let first = try deck { $0.place == 1 }
        let before = try now()
        try sortCard(into: 1, of: 4, hold: 2)
        moment("C4.27", "with-its-check", heldFor: 2)
        let said = try now(until: { $0.senses.saidCount > before.senses.saidCount }).senses.said(since: before.senses)
        check("C4.27", "Dropping it there says «Ya está en Perro»", said == [t("Already in %@", Pretend.dog.name)], "«\(said.joined(separator: "», «"))»")
        try undo()
        let back = try deck { $0.place == 1 }
        rest(1)
        let album = try now().library.album(Pretend.dog.id)
        check("C4.27", "… undo brings it back, and it stays in that album", back.date == first.date && album?.count == Pretend.dog.count, "\(album?.count ?? 0) photos")
        note("C4.27", "The gallery that has the photo shows a ✓", .review, "The first row of «with-its-check»")
    }

    // MARK: - No galleries yet

    func test6_noGalleries() throws {
        covers("C4.16")
        try open(day: Pretend.looseDay)
        try startDeck()
        let middle = CGPoint(x: 0.4, y: 0.5)
        try hold(40, from: middle, "C4.16", "no-galleries")
        let stays = !sees(t("Select Galleries"), within: 1)
        note("C4.16", "It shows «Añade galerías · Suelta para abrir Gestionar»", .review, "Look at «no-galleries»")
        let before = try now()
        try drag(from: middle, by: CGVector(dx: 62, dy: 0))
        try needScreen(t("Select Galleries"))
        check("C4.16", "Letting go past 50 points opens Gestionar, and not before", stays)
        let said = try now().senses.said(since: before.senses)
        check("C4.16", "… with a message", said.contains(t("Add a gallery first")), "«\(said.joined(separator: "», «"))»")
        try tap(t("Done"))
        try need(counter, "the deck")
        rest(0.6)
        try favoriteCard()
        check("C4.16", "… and a swipe up still gives a heart", try deck(until: \.hasHeart).hasHeart)
    }

    // MARK: - The setting

    func test7_theSetting() throws {
        covers("C4.17", "C4.30", "C4.31")
        // Each language: the setting, its two lines and the message.
        for language in ["es", "en", "de"] {
            let id = language == "es" ? "C4.17" : "C4.31"
            try open(galleries: [Pretend.dog.id], language: language)
            try openSettings()
            let right = t("Swipe right to sort, left to dismiss"), left = t("Swipe left to sort, right to dismiss")
            try reveal(app.staticTexts[right], "«\(right)»")
            let isRight = sees(t("Galleries panel")) && sees(t("Right")) && sees(t("Left"))
            snap(id, "right-\(language)")
            try tap(app.buttons[t("Left")], "«\(t("Left"))»")
            check(id, "In \(language): «\(t("Galleries panel"))», \(t("Right")) / \(t("Left")), and the line under it changes",
                  isRight && isGone(right) && sees(left, within: 3), "«\(right)» → «\(left)»")
            snap(id, "left-\(language)")
            try tap(t("Done"))

            // The side it was just set to, for real.
            try choose(album: Pretend.dog.name)
            try startDeck()
            let before = try now()
            try sortCard(into: 1, of: 1, side: .left)
            let said = try now(until: { $0.senses.saidCount > before.senses.saidCount }).senses.said(since: before.senses)
            check(id, "In \(language), dropping it on the left says «\(t("Already in %@", Pretend.dog.name))»", said == [t("Already in %@", Pretend.dog.name)],
                  "«\(said.joined(separator: "», «"))»")
        }
    }

    func test8_theGuideOnTheLeft() throws {
        covers("C4.30")
        try open(asNewUser: true, settings: ["swipePanelEdge": "left"])
        // The tour starts by itself: its second card says which way.
        try tap(t("Next"), within: 20)
        let text = t("Galleries are where photos land when you swipe left. Tap Galleries to make your first one.")
        check("C4.30", "The tour says «deslizas a la izquierda»", sees(text, within: 8), "«\(text)»")
        rest(0.5)
        snap("C4.30", "tour")
        try tap(t("Skip"))
        try startDeck()
        guard find(t("Sort"), within: 6) != nil else { throw lost("The swipe guide never showed") }
        rest(0.8)
        let everything = try screen()
        let sort = everything.first { $0.label == t("Sort") }?.frame.midX ?? .infinity
        let dismiss = everything.first { $0.label == t("Dismiss") }?.frame.midX ?? 0
        check("C4.30", "The guide has «Clasificar» on the left and «Descartar» on the right", sort < screenSize.width / 2 && dismiss > screenSize.width / 2)
        snap("C4.30", "guide")
    }
}
