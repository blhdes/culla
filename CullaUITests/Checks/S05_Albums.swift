//
//  S05_Albums.swift
//  CullaUITests
//
//  Section 12 of the list, first three parts: a gallery and its iPhone album
//  always agree, whatever is done in Culla or behind its back in Photos.
//

import XCTest

final class S05_Albums: SandboxCase {
    private let trip = Pretend.trip, dog = Pretend.dog

    // MARK: - The album was deleted in Photos

    func test1_theAlbumIsGone() throws {
        covers("C12.1", "C12.2")
        try open(galleries: [dog.id, trip.id], day: Pretend.looseDay, away: "delete-album \(dog.id)")
        try waitForHome()
        try leaveAndComeBack()
        rest(1)
        guard try now().library.album(dog.id) == nil else { throw lost("The album wasn't deleted behind Culla's back") }
        try openGalleries()
        try openGallery(dog.name)
        // Without an album to look at, it used to bring in the whole library.
        let photos = t("%lld photos", dog.count)
        check("C12.1", "With its album deleted, the gallery brings in no new photos", sees(photos, within: 4), "It should say «\(photos)»")
        snap("C12.1", "gallery")
        try pullSheetDown()

        try startDeck()
        try sortCard(into: 1, of: 2)
        let state = try now(within: 8) { $0.library.albums(named: dog.name).first?.photos.contains(Pretend.loose(1)) == true }
        let albums = state.library.albums(named: dog.name)
        check("C12.2", "Sorting a photo into it brings the album back, with the photo", albums.count == 1 && albums.first?.photos.contains(Pretend.loose(1)) == true,
              "\(albums.count) albums called «\(dog.name)», with \(albums.first?.count ?? 0) photos")
    }

    // MARK: - Two with the same name

    func test2_twoWithTheSameName() throws {
        covers("C12.3")
        try open(day: Pretend.looseDay)
        try openGalleries()
        try createGallery("Mar")
        try now { $0.library.albums(named: "Mar").count == 1 }
        try createGallery("Mar")
        let made = try now(until: { $0.library.albums(named: "Mar").count == 2 }).library.albums(named: "Mar")
        check("C12.3", "Two galleries with the same name get an album each", made.count == 2, "\(made.count) albums called «Mar»")
        for row in try galleryRows() where !row.isOn {
            try stayInFront()
            spot(CGPoint(x: row.frame.midX / screenSize.width, y: row.frame.midY / screenSize.height)).tap()
            rest(0.4)
        }
        try pullSheetDown()
        try startDeck()
        for row in 1...2 {
            try sortCard(into: row, of: 2)
            try deck { $0.place == row + 1 }
        }
        try now { $0.library.albums(named: "Mar").allSatisfy { $0.count == 1 } }
        try leaveDeck()

        try openGalleries()
        let first = try galleryRows()
        guard first.count == 2 else { throw lost("There should be two rows, and there are \(first.count)") }
        try deleteGallery("Mar", at: first[0].frame.midY / screenSize.height, t("Delete Gallery, Keep Photos"))
        let left = try now(within: 8) { $0.library.albums(named: "Mar").count == 1 }.library
        rest(1)
        let rows = try galleryRows()
        let isRight = rows.count == 1 && left.albums(named: "Mar").first?.photos == [Pretend.loose(2)] && left.deleted.isEmpty
        check("C12.3", "… and deleting one leaves the other with its album and its photo", isRight,
              "\(rows.count) galleries. Albums: \(left.albums(named: "Mar").map(\.photos)). Photos deleted: \(left.deleted.count)")
    }

    // MARK: - Names

    func test3_renaming() throws {
        covers("C12.4", "C12.12")
        try open(galleries: [dog.id, trip.id])
        try openGalleries()
        try renameGallery(dog.name, to: "Perrito")
        // Closed with a swipe, without tapping «Listo».
        try pullSheetDown()
        try waitForHome()
        let renamed = try now { $0.library.album(dog.id)?.name == "Perrito" }.library.album(dog.id)?.name
        check("C12.4", "Renaming and closing with a swipe renames the album too", renamed == "Perrito", "The album is called «\(renamed ?? "?")»")

        // Three of its photos go in Photos, and it gets another name straight away.
        try open(galleries: [dog.id, trip.id], away: "delete perro-01 perro-02 perro-03")
        try openGalleries()
        try leaveAndComeBack()
        try renameGallery(dog.name, to: "Perrazo")
        try tap(t("Done"))
        rest(3)
        let row = try galleryRows().first { $0.name == "Perrazo" }
        check("C12.12", "Renamed right after deleting three of its photos in Fotos: the name stays", row != nil)
        check("C12.12", "… and the count drops by three", row?.count == dog.count - 3, "\(row?.count ?? 0) photos, should be \(dog.count - 3)")
        app.terminate()
        try open(nil)
        try openGalleries()
        let later = try galleryRows().first { $0.name == "Perrazo" }
        let album = try now().library.album(dog.id)?.name
        check("C12.12", "… and both are still right after closing and opening Culla", later?.count == dog.count - 3 && album == "Perrazo",
              "Gallery: «\(later?.name ?? "?")», \(later?.count ?? 0) photos. Album: «\(album ?? "?")»")
    }

    // MARK: - One photo taken out

    func test4_onePhotoTakenOut() throws {
        covers("C12.5")
        try open(galleries: [dog.id], away: "take-out \(dog.id) perro-03")
        try waitForHome()
        try leaveAndComeBack()
        rest(1)
        try openGalleries()
        try deleteGallery(dog.name, t("Delete Gallery & Photos"))
        try answerDelete(true)
        let state = try now(within: 8) { $0.library.album(dog.id) == nil }
        check("C12.5", "A photo taken out of the album in Fotos survives deleting the gallery with its photos",
              state.library.deleted.count == dog.count - 1 && !state.library.deleted.contains("perro-03"), "\(state.library.deleted.count) deleted")
    }

    // MARK: - From the Manage sheet

    func test5_createdFromManage() throws {
        covers("C12.6")
        try open(galleries: [dog.id, trip.id], day: Pretend.looseDay)
        try startDeck()
        try openManage()
        try tap(t("Create New Gallery"))
        let field = try need(app.textFields.firstMatch, "the name field")
        field.typeText("Mar")
        try tap(app.buttons[t("Add")], "«\(t("Add"))»")
        rest(0.8)
        let last = try manageRows().last
        let albums = try now(until: { !$0.library.albums(named: "Mar").isEmpty }).library.albums(named: "Mar")
        check("C12.6", "A gallery made in «Gestionar» is ticked and last", last?.name == "Mar" && last?.isOn == true, "Last: «\(last?.name ?? "?")», ticked: \(last?.isOn == true)")
        check("C12.6", "… and its album shows up in Fotos", albums.count == 1)
        snap("C12.6", "manage")
    }

    // MARK: - Moving photos

    func test6_moving() throws {
        covers("C12.7", "C12.8")
        try open(galleries: [dog.id, trip.id])
        try choose(album: trip.name)
        try tap(t("Move out"))
        guard sees(t("Sorted photos are removed from the source album."), within: 3) else { throw lost("«\(t("Move out"))» wasn't picked") }
        try startDeck()
        func counts(_ state: PretendState) -> [Int] { [trip.id, dog.id].map { state.library.album($0)?.count ?? 0 } }

        try sortCard(into: 1, of: 2)
        let moved = counts(try now { counts($0) == [trip.count - 1, dog.count + 1] })
        check("C12.7", "«Sacar» takes the photo out of its album and into the other", moved == [trip.count - 1, dog.count + 1], "«Viaje» \(moved[0]), «Perro» \(moved[1])")
        try undo()
        let back = counts(try now { counts($0) == [trip.count, dog.count] })
        check("C12.7", "… and undo puts it back", back == [trip.count, dog.count], "«Viaje» \(back[0]), «Perro» \(back[1])")

        try deck { $0.place == 1 }
        try sortCard(into: 2, of: 2)
        try deck { $0.place == 2 }
        rest(1.5)
        let same = counts(try now())
        check("C12.8", "Dropped on the gallery it comes from, it stays in the album", same == [trip.count, dog.count], "«Viaje» \(same[0]), «Perro» \(same[1])")
    }

    // MARK: - Leaving right away

    func test7_leavingRightAway() throws {
        covers("C12.9")
        // Slow: the album needs a second, and Culla is in the background long before.
        try open(galleries: [dog.id], day: Pretend.looseDay, isSlow: true)
        try startDeck()
        try sortCard(into: 1, of: 1)
        XCUIDevice.shared.press(.home)
        rest(4)
        app.terminate()
        try open(nil)
        let album = try now().library.album(dog.id)
        check("C12.9", "Sorted and left straight away: the photo is in its album", album?.count == dog.count + 1 && album?.photos.contains(Pretend.loose(1)) == true,
              "\(album?.count ?? 0) photos in «\(dog.name)»")
    }

    // MARK: - A big gallery

    func test8_aBigGallery() throws {
        covers("C12.10")
        try open(.big, galleries: ["album-01", "album-02"])
        try openGalleries()
        let name = "Archivo 01"
        try openGallery(name)
        let shown = time(upTo: 30) { sees(t("%lld photos", 5_000)) }
        check("C12.10", "A gallery of 5,000 photos opens", seconds: shown, under: 4)
        try tap(app.buttons[t("Delete gallery")], "the bin of the gallery")
        try tap(t("Remove from Culla"))
        let gone = time(upTo: 30) { !app.buttons[t("Delete gallery")].exists && galleryButton("Archivo 02").exists }
        check("C12.10", "… and «Quitar de Culla» doesn't freeze the screen", seconds: gone, under: 3)
        let album = try now().library.album("album-01")?.count
        check("C12.10", "… and it's gone, and its album isn't", !galleryButton(name).exists && album == 5_000)
    }
}
