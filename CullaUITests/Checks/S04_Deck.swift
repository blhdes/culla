//
//  S04_Deck.swift
//  CullaUITests
//
//  Section 4 of the list, first half: the four directions, undo, the timer
//  and deleting from the deck. The galleries panel is in `S04_Panel`.
//

import XCTest

final class S04_Deck: SandboxCase {
    private let dog = Pretend.dog.id

    /// The album in the pretend library, once it has `count` photos.
    private func album(_ id: String, with count: Int) throws -> PretendState.Library.Album {
        guard let album = try now(until: { $0.library.album(id)?.count == count }).library.album(id) else {
            throw lost("The album \(id) isn't in the pretend library")
        }
        return album
    }

    // MARK: - The four directions

    func test1_theFourDirections() throws {
        covers("C4.1", "C4.3", "C4.10")
        try open(galleries: [dog, Pretend.trip.id], day: Pretend.looseDay)
        try startDeck()
        guard try isUp(1) else { throw lost("The first card isn't the first photo of that day") }

        let start = try now()
        try sortCard(into: 1, of: 2)
        check("C4.1", "Toward the galleries: the next photo is up at once", seconds: try time(upTo: 6) { try deck().place == 2 }, under: 1.5)
        rest(0.3)
        snap("C4.1", "next-photo")
        let sorted = try album(dog, with: 12)
        check("C4.1", "… and the photo is in the gallery's album", sorted.photos.contains(Pretend.loose(1)) && sorted.count == 12)
        let said = try now().senses.said(since: start.senses)
        check("C4.1", "… with a message", said.contains("→ \(Pretend.dog.name)"), "«\(said.joined(separator: "», «"))»")

        try dismissCard()
        check("C4.1", "The other way: dismissed, and the next one is up at once", seconds: try time(upTo: 6) { try deck().place == 3 }, under: 1.5)
        check("C4.1", "… and it can be deleted from the deck", sees(t("Delete %lld", 1), within: 3))

        // The third loose photo is a favorite already; the fourth isn't.
        try skipCard()
        guard try isUp(4) else { throw lost("Skipping a photo didn't bring the next one") }
        try favoriteCard()
        let favorite = try now(until: { $0.library.favorites.contains(Pretend.loose(4)) })
        let liked = try deck(until: \.hasHeart)
        check("C4.1", "Up: the photo gets its heart and stays", favorite.library.favorites.contains(Pretend.loose(4)) && liked.hasHeart && liked.place == 4,
              "In Photos: \(favorite.library.favorites.contains(Pretend.loose(4))). On the date: \(liked.hasHeart)")

        try shareCard()
        let title = try need(app.staticTexts["sandbox.share.title"], "the share menu").label
        let date = words.shortDate(Pretend.looseDate(4))
        check("C4.1", "Down: the share menu opens", true)
        check("C4.10", "The share title has that photo's date", title.contains(date), "«\(title)», expected «\(date)»")
        snap("C4.10", "share")
        try tap(app.buttons["sandbox.share.close"], "«Cerrar»")
        check("C4.1", "… and the photo is still up after it", try isUp(4))
        try leaveDeck()

        // One that's in the gallery already, from an imported album.
        try choose(album: Pretend.dog.name)
        try startDeck()
        let first = try deck { $0.place == 1 }
        let before = try now()
        try sortCard(into: 1, of: 2)
        try deck { $0.place == 2 }
        rest(1)
        var after = try now()
        let already = after.senses.said(since: before.senses)
        let whole = after.library.album(dog)?.photos ?? []
        check("C4.3", "Sorting a photo where it already is doesn't double it", whole.count == 12 && Set(whole).count == 12, "\(whole.count) photos in the album")
        check("C4.3", "… and says so", already.contains(t("Already in %@", Pretend.dog.name)), "«\(already.joined(separator: "», «"))»")
        try undo()
        let back = try deck { $0.place == 1 }
        rest(1)
        after = try now()
        check("C4.3", "… and undo brings it back without taking it out of the album",
              back.date == first.date && after.library.album(dog)?.count == 12, "Card: \(back.date)")
        try leaveDeck()
        try openGalleries()
        check("C4.3", "… the gallery has it once too", try galleryCounts()[Pretend.dog.name] == 12)
    }

    // MARK: - Doing the next thing before Photos has finished

    func test2_rightAway() throws {
        covers("C4.2", "C4.8")
        // Slow: Photos takes a second to save anything, so the robot is quicker.
        try open(galleries: [dog], day: Pretend.looseDay, isSlow: true)
        try startDeck()
        try sortCard(into: 1, of: 1)
        try undo()
        check("C4.2", "Undo straight away brings the photo back", try isUp(1))
        rest(4)
        let album = try now().library.album(dog)
        check("C4.2", "… and the album ends up without it", album?.count == 11 && album?.photos.contains(Pretend.loose(1)) == false, "\(album?.count ?? 0) photos")

        try favoriteCard()
        try dismissCard()
        let early = try deck { $0.place == 2 }
        rest(2.5)
        let late = try deck()
        check("C4.8", "Favorite and dismiss straight away: the next card has no heart of its own", early.place == 2 && !early.hasHeart && !late.hasHeart,
              "At once: \(early.hasHeart). Later: \(late.hasHeart)")
        try undo()
        let first = try deck { $0.place == 1 && $0.hasHeart }
        check("C4.8", "… and the first one kept its heart", first.hasHeart)
    }

    // MARK: - Deleting from the deck

    func test3_deleteThree() throws {
        covers("C4.5")
        try open(galleries: [dog], day: Pretend.looseDay)
        try startDeck()
        try sortCard(into: 1, of: 1)
        try deck { $0.place == 2 }
        for place in 3...5 {
            try dismissCard()
            try deck { $0.place == place }
        }
        try tap(t("Delete %lld", 3))
        try answerDelete(true)
        let after = try now { $0.library.deleted.count == 3 }
        check("C4.5", "The three dismissed photos are deleted", after.library.deleted == (2...4).map(Pretend.loose), after.library.deleted.joined(separator: ", "))
        check("C4.5", "… and Culla says so", sees(t("%lld photos deleted", 3), within: 3))
        rest(3)
        // The sort from before is the only thing left to undo.
        check("C4.5", "Undo doesn't offer them any more", try undoCount() == 1)
        try undo()
        check("C4.5", "… it brings back the one sorted before, not an empty card", try isUp(1) && !sees(t("Can't show this photo")))
        snap("C4.5", "after-undo")
        check("C4.5", "… and then there's nothing else to undo", try undoCount() == 0)
    }

    func test4_deletedInPhotos() throws {
        covers("C4.6")
        try open(day: Pretend.looseDay, away: "delete \(Pretend.loose(1))")
        try startDeck()
        try dismissCard()
        try deck { $0.place == 2 }
        // Meanwhile, someone deletes that same photo in Photos.
        try leaveAndComeBack()
        guard try now(until: { $0.library.deleted == [Pretend.loose(1)] }).library.deleted.count == 1 else { throw lost("The photo wasn't deleted behind Culla's back") }
        rest(1)
        if try undoCount() > 0 { try undo() }
        rest(1.5)
        let card = try deck()
        check("C4.6", "Undo after deleting that photo in Fotos leaves no empty card",
              card.date == words.date(Pretend.looseDate(2)) && !sees(t("Can't show this photo")), "Card: \(card.date.isEmpty ? "none" : card.date)")
        snap("C4.6", "after-undo")
    }

    func test5_aBigTrash() throws {
        covers("C4.9")
        // Slow: 220 sizes to measure, and a delete that takes a few seconds.
        try open(trash: "220", isSlow: true)
        let before = try now().library.photos
        try openTrash()
        try tap(t("Delete All"))
        let start = Date()
        let isAsked = time(upTo: 20) { app.alerts.firstMatch.exists } != nil
        check("C4.9", "220 photos: iOS asks without a freeze", seconds: isAsked ? Date().timeIntervalSince(start) : nil, under: 2.5)
        snap("C4.9", "question")
        try answerDelete(true)
        try tap(t("Recover All"))
        let after = try now(within: 15) { $0.library.photos == before - 220 }
        check("C4.9", "All of them are deleted", after.library.photos == before - 220, "\(before) photos before, \(after.library.photos) after")
        rest(1)
        snap("C4.9", "after")
        check("C4.9", "… and «Recuperar» does nothing meanwhile", sees(t("No Dismissed Photos"), within: 6),
              "The trash is empty, and none of the 220 came back")
        try tap(t("Done"))
        try startDeck()
        check("C4.9", "… and the deck works as usual afterwards", try deck { $0.place == 1 }.place == 1)
    }

    // MARK: - The timer, the summary and the end

    func test6_theTimer() throws {
        covers("C4.4", "C4.11", "C12.20")
        try open(galleries: [dog], day: Pretend.looseDay)
        try waitForHome()
        try setTimer(minutes: 2)
        try startDeck()
        snap("C4.11", "deck")

        // It used to stop with a finger on the screen: two long touches in a row.
        let first = try timeLeft(), start = Date()
        for _ in 0..<2 { try drag(from: CGPoint(x: 0.5, y: 0.5), by: CGVector(dx: -45, dy: 0), speed: 30, hold: 6) }
        let counted = first - (try timeLeft()), passed = Date().timeIntervalSince(start)
        check("C4.4", "The timer keeps counting with a finger on the photo", abs(Double(counted) - passed) <= 2,
              String(format: "%.0f seconds passed and it counted %d", passed, counted))

        try sortCard(into: 1, of: 1)
        try deck { $0.place == 2 }
        try sortCard(into: 1, of: 1)
        try deck { $0.place == 3 }
        try dismissCard()
        try deck { $0.place == 4 }
        try skipCard()
        try deck { $0.place == 5 }
        step = "waiting for the two minutes to pass"
        guard find(t("Session Complete"), within: 130) != nil else { throw lost("The summary never showed") }
        rest(0.6)
        snap("C4.11", "summary")
        let numbers = try ["Time", "Reviewed", "Sorted", "summary.dismissed", "Galleries"].map { try value(beside: t($0)) ?? "?" }
        check("C4.11", "The summary has the right numbers", numbers == ["2 min", "4", "2", "1", "1"], "Time, reviewed, sorted, dismissed, galleries: \(numbers.joined(separator: ", "))")
        // The whole picture of the screen is what VoiceOver can reach.
        let spoken = Set(try screen().map(\.label))
        let unread = ["Session Complete", "Time", "Galleries", "Keep Going", "Done"].filter { !spoken.contains(t($0)) }
        check("C12.20", "… and VoiceOver can read all of it", unread.isEmpty, "It can't reach: \(unread.joined(separator: ", "))")
        try tap(t("Keep Going"))
        let isSameCard = try deck { $0.place == 5 }.place == 5
        check("C4.11", "… and «Seguir» goes back to the same card", isGone(t("Session Complete")) && isSameCard)
        try leaveDeck()

        // The end of a deck: the three photos of one album.
        try choose(album: "Amigos")
        try startDeck()
        for place in 2...3 {
            try skipCard()
            try deck { $0.place == place }
        }
        try skipCard()
        check("C4.11", "At the end it says there are no more photos",
              sees(t("No more photos"), within: 5) && sees(t("All photos from this date have been sorted or dismissed.")))
        rest(0.5)
        snap("C4.11", "no-more-photos")
        try tap(t("Back to Calendar"))
        try waitForHome()

        // The iPhone's own status bar is off, unless it's on in Settings.
        try open(day: Pretend.looseDay, settings: ["statusBarVisible": "YES"])
        try startDeck()
        snap("C4.11", "with-status-bar")
        note("C4.11", "Summary, empty state, top buttons and status bar look as before", .review, "Look at the four frames")
    }

    // MARK: - A long name

    func test7_aLongName() throws {
        covers("C4.1")
        try open(galleries: [Pretend.long.id], day: Pretend.looseDay)
        try startDeck()
        let back = try need(app.buttons["swipe.back"], "the back button").frame
        try sortCard(into: 1, of: 1)
        let message = try need(app.staticTexts["→ \(Pretend.long.name)"], "the message", within: 3).frame
        snap("C4.1", "long-name")
        check("C4.1", "The message of a very long gallery name leaves the back button alone",
              !message.intersects(back.insetBy(dx: -4, dy: 0)) && message.maxX < screenSize.width, "Message: \(message.integral). Button: \(back.integral)")
    }

    /// The seconds the timer says are left.
    private func timeLeft() throws -> Int {
        guard let text = try screen().first(where: { $0.label.range(of: #"^\d+:\d\d$"#, options: .regularExpression) != nil })?.label else {
            throw lost("There's no timer on screen")
        }
        let parts = text.split(separator: ":").compactMap { Int($0) }
        return parts[0] * 60 + parts[1]
    }
}
