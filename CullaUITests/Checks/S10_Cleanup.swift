//
//  S10_Cleanup.swift
//  CullaUITests
//
//  Section 10 of the list, Part C: Culla forgets the photos that were deleted.
//  What it writes down meanwhile ([cleanup]…) the report reads from the log.
//

import XCTest

final class S10_Cleanup: SandboxCase {

    func test1_twentyInARow() throws {
        covers("C10.C.2", "C10.C.3")
        let galleries = Pretend.small.prefix(4).map(\.id)
        try open(galleries: galleries, day: Pretend.looseDay)
        try startDeck()
        let start = Date()
        for place in 2...21 {
            try sortCard(into: place % 4 + 1, of: 4)
            guard try deck(within: 4, until: { $0.place == place }).place == place else { throw lost("Photo \(place - 1) of 20 didn't go") }
        }
        let seconds = Date().timeIntervalSince(start)
        func sorted(_ state: PretendState) -> Int { galleries.reduce(-12) { $0 + (state.library.album($1)?.count ?? 0) } }
        let after = try now(within: 15) { sorted($0) == 20 }
        check("C10.C.2", "20 photos into galleries, one after another: all of them are in their albums", sorted(after) == 20,
              String(format: "%d photos in %.0f s", sorted(after), seconds))
        // The cleanup writes its line down a moment after the last change.
        rest(4)

        try leaveDeck()
        try openCalendar()
        rest(1)
        snap("C10.C.3", "calendar")
        // Under each day's number, a strip with its photos.
        let days = try screen().filter { photoCount(in: $0.value) != nil && $0.frame.minY > 0 && $0.frame.maxY < screenSize.height }
        let strips = days.map { CGRect(x: $0.frame.minX, y: $0.frame.minY + 34, width: $0.frame.width, height: 44) }
        let grey = greyTiles(among: strips)
        check("C10.C.3", "Right after that, the calendar has no grey days", !days.isEmpty && grey == 0, "\(days.count) days with photos on screen, \(grey) grey")
    }

    func test2_deletedInPhotos() throws {
        covers("C10.C.4", "C10.C.5")
        let dog = Pretend.dog
        try open(galleries: [dog.id], day: Pretend.looseDay, away: "delete \(Pretend.loose(1))")
        try startDeck()
        try sortCard(of: 1)
        guard try now(until: { $0.library.album(dog.id)?.count == 12 }).library.album(dog.id)?.count == 12 else { throw lost("The photo didn't get to its album") }
        try leaveDeck()
        // Meanwhile, that same photo is deleted in Photos.
        try leaveAndComeBack()
        try openGalleries()
        var count = 0
        let seconds = try time(upTo: 10) {
            count = try galleryRows().first?.count ?? 0
            return count == dog.count
        }
        check("C10.C.4", "Sorted and then deleted in Fotos: its gallery drops it in a few seconds", seconds != nil, "\(count) photos, should be \(dog.count)")
        try openGallery(dog.name)
        rest(1)
        snap("C10.C.4", "gallery")
        let tiles = try gridTiles()
        let grey = greyTiles(among: tiles)
        check("C10.C.4", "… and there's no grey tile for it", !tiles.isEmpty && grey == 0, "\(tiles.count) photos looked at, \(grey) grey")
        try pullSheetDown()

        // Dismissed in Culla, and the trash emptied.
        try startDeck()
        try dismissCard()
        try deck { $0.place == 2 }
        try leaveDeck()
        try openTrash()
        try tap(t("Delete All"))
        try answerDelete(true)
        let after = try now { $0.library.deleted.count == 2 }
        rest(3)
        let isEmpty = sees(t("No Dismissed Photos"))
        try tap(t("Done"))
        try startDeck()
        let works = try deck { $0.place == 1 }.place == 1
        check("C10.C.5", "Emptying the trash: the photo goes, and everything else works as before",
              after.library.deleted.count == 2 && isEmpty && works && after.library.album(dog.id)?.count == dog.count)
    }
}
