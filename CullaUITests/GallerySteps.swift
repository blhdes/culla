//
//  GallerySteps.swift
//  CullaUITests
//
//  Getting around the galleries: the Galleries sheet, «Gestionar» and Import.
//

import XCTest

extension SandboxCase {
    // MARK: - Reading the lists

    /// Every gallery's row has a button to use it for swiping, and only one.
    func galleryButton(_ name: String) -> XCUIElement { app.buttons[t("Use %@ for swiping", name)] }

    /// How far down the screen a gallery's row is, from 0 to 1.
    func galleryHeight(_ name: String) throws -> CGFloat {
        try need(galleryButton(name), "the row of «\(name)»").frame.midY / screenSize.height
    }

    func openGallery(_ name: String) throws {
        let height = try galleryHeight(name)
        step = "opening «\(name)»"
        try stayInFront()
        spot(CGPoint(x: 0.5, y: height)).tap()
        // Its trash button: the name is also on the row it came from.
        try need(app.buttons[t("Delete gallery")], "«\(name)» open")
    }

    /// One row of a list of galleries.
    struct GalleryRow {
        let name: String, count: Int
        /// On for swiping.
        let isOn: Bool
        let frame: CGRect
    }

    /// The rows of the Galleries sheet that are on screen, from the top.
    func galleryRows() throws -> [GalleryRow] {
        let everything = try screen()
        // «Usar X al deslizar», with room for the name.
        let around = t("Use %@ for swiping", "|").components(separatedBy: "|")
        let circles = everything.filter { $0.type == .button && !$0.label.isEmpty && $0.label.hasPrefix(around[0]) && $0.label.hasSuffix(around[1]) }
        return circles.sorted { $0.frame.minY < $1.frame.minY }.map { circle in
            let name = String(circle.label.dropFirst(around[0].count).dropLast(around[1].count))
            let row = everything.filter { $0.frame.minY <= circle.frame.midY && $0.frame.maxY >= circle.frame.midY && $0.frame.height < 160 }
            return GalleryRow(name: name, count: row.compactMap { photoCount(in: $0.label) }.first ?? -1, isOn: circle.isSelected, frame: circle.frame)
        }
    }

    /// The rows of the «Gestionar» sheet that are on screen, from the top.
    func manageRows() throws -> [GalleryRow] {
        try screen().compactMap { seen -> GalleryRow? in
            guard seen.type == .button, let count = photoCount(in: seen.label) else { return nil }
            let words = t("%lld photos", count)
            let name = seen.label.dropLast(words.count).trimmingCharacters(in: CharacterSet(charactersIn: ", "))
            return GalleryRow(name: name, count: count, isOn: seen.isSelected, frame: seen.frame)
        }.sorted { $0.frame.minY < $1.frame.minY }
    }

    /// 40 in «Viaje, 40 fotos».
    func photoCount(in label: String) -> Int? {
        // One photo has its own word: «1 foto», «7 fotos».
        let words = [7, 1].map { t("%lld photos", $0).filter { !$0.isNumber } }
        guard let word = words.first(where: label.hasSuffix) else { return nil }
        let digits = label.dropLast(word.count).reversed().prefix { $0.isNumber || $0 == "." || $0 == "," }.filter(\.isNumber)
        return Int(String(digits.reversed()))
    }

    /// The number of photos each gallery says it has, going down the whole list.
    func galleryCounts() throws -> [String: Int] {
        step = "reading the galleries' photo counts"
        var counts: [String: Int] = [:]
        for page in 0..<6 {
            let before = counts.count
            for row in try galleryRows() { counts[row.name] = row.count }
            if page > 0, counts.count == before { break }
            try drag(from: CGPoint(x: 0.5, y: 0.8), to: CGPoint(x: 0.5, y: 0.35), hold: 0.3)
        }
        return counts
    }

    /// Asks to delete a gallery from its row, and picks an answer.
    func deleteGallery(_ name: String, _ answer: String?) throws {
        try deleteGallery(name, at: try galleryHeight(name), answer)
    }

    /// The same for one of two galleries with the same name, by its place on screen.
    func deleteGallery(_ name: String, at height: CGFloat, _ answer: String?) throws {
        step = "swiping the row of «\(name)»"
        try drag(from: CGPoint(x: 0.85, y: height), to: CGPoint(x: 0.35, y: height), hold: 0.2)
        try tap(t("Delete gallery"))
        guard find(t("Delete \"%@\"?", name)) != nil else { throw lost("Culla didn't ask about «\(name)»") }
        if let answer { try tap(answer) }
    }

    /// Turns on Edit and writes another name over a gallery's.
    func renameGallery(_ name: String, to newName: String) throws {
        try tap(t("Edit"))
        try type(newName, in: app.textFields.matching(NSPredicate(format: "value == %@", name)).firstMatch, "the name field of «\(name)»")
    }

    func createGallery(_ name: String) throws {
        try tap(t("New Gallery"))
        try tap(t("Create New"))
        let alert = try need(app.alerts.firstMatch, "the name question")
        try type(name, in: alert.textFields.firstMatch, "the name field")
        try tap(alert.buttons[t("Create")], "«\(t("Create"))»")
        try need(galleryButton(name).firstMatch, "the row of «\(name)»")
    }

    /// With Import Albums open: picks some, imports them, and waits for it to close.
    func importAlbums(_ names: [String], within seconds: TimeInterval = 60) throws {
        try needScreen(t("Import Albums"))
        for name in names { try tapInList(name) }
        try tap(t("Import"))
        step = "waiting for the import to end"
        guard isGone(t("Import Albums"), within: seconds) else { throw lost("The import didn't end") }
    }
}
