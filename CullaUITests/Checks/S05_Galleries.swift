//
//  S05_Galleries.swift
//  CullaUITests
//
//  Sections 5 and 6 of the list: the question before deleting a gallery, the
//  Galleries sheet, and photos deleted outside Culla. What happens to the
//  iPhone's albums is in `S05_Albums`.
//

import XCTest

final class S05_Galleries: SandboxCase {
    private let trip = Pretend.trip, dog = Pretend.dog

    // MARK: - The question

    /// Points between Culla's question and what asked for it. iOS 26 opens it
    /// as a bubble beside it; before that it's always at the bottom.
    private func distance(from source: CGRect, _ name: String) throws -> CGFloat {
        rest(0.6)
        let words = [t("Delete \"%@\"?", name), t("Delete Gallery & Photos"), t("Delete Gallery, Keep Photos"), t("Remove from Culla")]
        let pieces = try screen().filter { words.contains($0.label) && $0.frame.height > 0 }.map(\.frame)
        guard let first = pieces.first else { throw lost("Culla's question isn't on screen") }
        let question = pieces.dropFirst().reduce(first) { $0.union($1) }
        return max(question.minY - source.maxY, source.minY - question.maxY, 0)
    }

    /// Closes the question without answering, by touching away from it.
    private func closeQuestion(_ name: String) throws {
        step = "closing the question without answering"
        let question = t("Delete \"%@\"?", name)
        if let cancel = find(t("Cancel"), within: 0.3) { cancel.tap() }
        for height in [0.93, 0.12] where sees(question) {
            try stayInFront()
            spot(CGPoint(x: 0.5, y: height)).tap()
            rest(0.8)
        }
        guard isGone(question) else { throw lost("The question doesn't close") }
    }

    func test1_theQuestion() throws {
        covers("C5.1", "C5.2")
        try open(galleries: Pretend.ten.map(\.id))
        try openGalleries()
        let start = try now()
        let row = try need(galleryButton(dog.name), "the row of «\(dog.name)»").frame
        try deleteGallery(dog.name, nil)
        let far = try distance(from: row, dog.name)
        snap("C5.1", "question")
        check("C5.1", "The question opens next to the row", far < 60, "\(Int(far)) points away")
        try closeQuestion(dog.name)
        let albums = try now().library.albums.count
        check("C5.1", "… closing it changes nothing", galleryButton(dog.name).exists && albums == start.library.albums.count)

        try deleteGallery(dog.name, t("Remove from Culla"))
        let question = t("Delete \"%@\"?", dog.name)
        let isClosed = isGone(question, within: 3)
        var cameBack = false
        _ = time(upTo: 2) { cameBack = cameBack || sees(question); return cameBack }
        moment("C5.1", "after-the-answer", heldFor: 3)
        check("C5.1", "… answering removes the row, and the question doesn't flash back", isClosed && !cameBack && !galleryButton(dog.name).exists)
        check("C5.1", "… and «Quitar de Culla» leaves its album alone", try now().library.album(dog.id)?.count == dog.count)

        // From inside a gallery, with its bin.
        try openGallery(trip.name)
        let bin = app.buttons[t("Delete gallery")]
        let corner = try need(bin, "the bin of the gallery").frame
        bin.tap()
        guard find(t("Delete \"%@\"?", trip.name)) != nil else { throw lost("Culla didn't ask about «\(trip.name)»") }
        let away = try distance(from: corner, trip.name)
        snap("C5.2", "question")
        check("C5.2", "Inside a gallery, the question opens next to the bin", away < 60, "\(Int(away)) points away")
        try closeQuestion(trip.name)
        let left = try now().library.album(trip.id)?.count
        check("C5.2", "… and closing it changes nothing", bin.exists && left == trip.count)
    }

    // MARK: - Deleting its photos too

    func test2_withItsPhotos() throws {
        covers("C5.3", "C5.4")
        // While Culla is away, someone hides two photos of the album.
        try open(galleries: [trip.id, dog.id], away: "hide viaje-01 viaje-02")
        try openGalleries()
        try deleteGallery(trip.name, t("Delete Gallery & Photos"))
        try answerDelete(false)
        rest(1.5)
        var state = try now()
        let row = try galleryRows().first { $0.name == trip.name }
        check("C5.3", "«No permitir»: the gallery and its album stay as they were",
              row?.count == trip.count && row?.isOn == true && state.library.album(trip.id)?.count == trip.count && state.library.deleted.isEmpty,
              "Gallery: \(row?.count ?? 0). Album: \(state.library.album(trip.id)?.count ?? 0). Deleted: \(state.library.deleted.count)")
        snap("C5.3", "after-no")

        try leaveAndComeBack()
        rest(1)
        try deleteGallery(trip.name, t("Delete Gallery & Photos"))
        try answerDelete(true)
        state = try now(within: 10) { $0.library.album(trip.id) == nil }
        check("C5.4", "Deleting a gallery with its photos deletes the hidden ones too",
              state.library.deleted.count == trip.count && state.library.deleted.contains("viaje-01") && state.library.deleted.contains("viaje-02"),
              "\(state.library.deleted.count) of \(trip.count) deleted")
        check("C5.4", "… and the gallery and its album go", state.library.album(trip.id) == nil && !galleryButton(trip.name).exists)
    }

    // MARK: - The Manage sheet

    func test3_orderAndCount() throws {
        covers("C5.5", "C5.6")
        try open(galleries: Pretend.small.prefix(5).map(\.id), day: Pretend.looseDay)
        try startDeck()
        try openManage()
        let order = try manageRows().map(\.name)
        guard order.count == 5 else { throw lost("«Gestionar» should have 5 galleries, and it has \(order.count)") }

        // With a search on, moving a row must do nothing: it would mix up the ones that don't show.
        let field = app.searchFields.firstMatch
        if !field.exists { try drag(from: CGPoint(x: 0.5, y: 0.3), to: CGPoint(x: 0.5, y: 0.5)) }
        try tap(field, "the search field")
        field.typeText("o")
        rest(0.6)
        let found = try manageRows()
        snap("C5.5", "searching")
        guard found.count >= 2 else { throw lost("Searching «o» should leave at least two galleries, and it leaves \(found.count)") }
        try move(found[0], under: found[1])
        // Out of the search with the ✕ beside the field. «Listo» isn't there until then.
        step = "closing the search"
        let box = field.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: (box.maxX + screenSize.width) / 2, dy: box.midY)).tap()
        rest(1)
        let kept = try manageRows().map(\.name)
        check("C5.5", "Reordering while searching keeps the order", kept == order, "Before: \(order.joined(separator: ", ")). After: \(kept.joined(separator: ", "))")

        // The same gesture without a search does move it, or the check above would prove nothing.
        try tap(t("Done"))
        try openManage()
        let rows = try manageRows()
        try move(rows[0], under: rows[2])
        let moved = try manageRows().map(\.name)
        note("C5.5", "… and without a search the same gesture does move it", moved != order ? .pass : .review,
             moved != order ? moved.joined(separator: ", ") : "It didn't move either, so the check above proves nothing: try both by hand")

        let before = sees(t("%lld of %lld selected", 5, 10))
        try tap(t("Done"))
        try leaveDeck()
        try openGalleries()
        try deleteGallery("Bici", t("Remove from Culla"))
        guard time(upTo: 5, until: { !galleryButton("Bici").exists }) != nil else { throw lost("«Bici» is still there") }
        try pullSheetDown()
        try startDeck()
        try openManage()
        check("C5.6", "Deleting a gallery that was in the panel: «5 de 10» drops to «4 de 10»", before && sees(t("%lld of %lld selected", 4, 10), within: 3))
        snap("C5.6", "four-of-ten")
    }

    private func move(_ row: GalleryRow, under other: GalleryRow) throws {
        step = "moving «\(row.name)» under «\(other.name)»"
        try stayInFront()
        let corner = app.coordinate(withNormalizedOffset: .zero)
        let from = corner.withOffset(CGVector(dx: row.frame.midX, dy: row.frame.midY))
        let to = corner.withOffset(CGVector(dx: other.frame.midX, dy: other.frame.maxY + 8))
        from.press(forDuration: 1.2, thenDragTo: to, withVelocity: XCUIGestureVelocity(120), thenHoldForDuration: 0.6)
        rest(1)
    }

    // MARK: - The card at the top

    func test4_theCardAtTheTop() throws {
        covers("C5.7")
        try open(galleries: [dog.id, trip.id], day: Pretend.looseDay)
        try openGalleries()
        let empty = try need(app.buttons["galleries.stats"], "the card at the top").label
        check("C5.7", "With only imported photos the card says 0", empty.hasPrefix("0") && empty.contains(t("photos sorted")), "«\(empty)»")
        try pullSheetDown()
        try startDeck()
        for place in 2...4 {
            try sortCard(into: place % 2 + 1, of: 2)
            try deck { $0.place == place }
        }
        try leaveDeck()
        try openGalleries()
        let label = try need(app.buttons["galleries.stats"], "the card at the top").label
        check("C5.7", "After sorting 3, it says 3 and a streak of 1 day", label.filter(\.isNumber) == "31", "«\(label)»")
        snap("C5.7", "card")
    }

    // MARK: - Photos deleted outside Culla

    func test5_deletedOutside() throws {
        covers("C6.1")
        try open(galleries: [dog.id], trash: "5", away: "delete perro-01 perro-02 \(Pretend.loose(1)) \(Pretend.loose(2))")
        try waitForHome()
        try leaveAndComeBack()
        rest(2)
        try openGalleries()
        let row = try galleryRows().first
        check("C6.1", "Deleted in Fotos while Culla was in the background: the gallery drops them", row?.count == 9, "\(row?.count ?? 0) photos, should be 9")
        try openGallery(dog.name)
        rest(1)
        snap("C6.1", "gallery")
        try lookForGreyTiles("the gallery")
        try pullSheetDown()
        try openTrash()
        check("C6.1", "… and the trash too", sees(t("%lld photos", 3), within: 3))
        rest(1)
        snap("C6.1", "trash")
        try lookForGreyTiles("the trash")

        // The same with Culla closed.
        try open(nil, closed: "delete perro-03 \(Pretend.loose(3))")
        try waitForHome()
        rest(2)
        try openTrash()
        let isRight = sees(t("%lld photos", 2), within: 3)
        try tap(t("Done"))
        try openGalleries()
        let left = try galleryRows().first?.count
        check("C6.1", "… and the same when Culla was closed", isRight && left == 8, "Gallery: \(left ?? 0), should be 8. Trash right: \(isRight)")
    }

    func test6_deletedWithTheTrashOpenAndRecovered() throws {
        covers("C6.2", "C6.3")
        try open(galleries: [dog.id], trash: "5", away: "delete \(Pretend.loose(1))")
        try openTrash()
        guard sees(t("%lld photos", 5), within: 5) else { throw lost("The trash doesn't have its five photos") }
        try leaveAndComeBack()
        check("C6.2", "Deleted in Fotos with the trash open: it goes from the trash at once", sees(t("%lld photos", 4), within: 3))
        rest(1)
        snap("C6.2", "open-trash")
        try tap(t("Done"))

        // Deleted and recovered in Fotos before Culla opens again.
        try open(nil, closed: "delete perro-01; recover perro-01")
        try waitForHome()
        rest(5) // Culla looks for photos that are gone two seconds after opening.
        try openGalleries()
        let count = try galleryRows().first?.count
        check("C6.3", "Deleted and then recovered in Fotos: it's still in its gallery", count == dog.count, "\(count ?? 0) photos, should be \(dog.count)")
    }

    private func lookForGreyTiles(_ place: String) throws {
        let tiles = try gridTiles()
        let grey = greyTiles(among: tiles)
        check("C6.1", "No grey tiles in \(place)", !tiles.isEmpty && grey == 0, "\(tiles.count) photos looked at, \(grey) grey")
    }
}
