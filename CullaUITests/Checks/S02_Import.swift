//
//  S02_Import.swift
//  CullaUITests
//
//  Section 2 of the list, and the big imports of Part B (section 10).
//

import XCTest

final class S02_Import: SandboxCase {

    // MARK: - The first import: twelve albums

    func test1_twelveAlbums() throws {
        covers("C2.1", "C2.2", "C2.3", "C2.4", "C2.5", "C2.6", "C2.7", "C2.8", "C2.9", "C2.10")
        // Slow: each album takes as long as a big one, so there's time to look.
        try open(isSlow: true)
        try openGalleries()
        try tap(t("New Gallery"))
        try tap(t("Import from Phone"))
        check("C2.1", "The sheet opens without a pause", seconds: time(upTo: 10) { isImporting }, under: 1.5)

        // All the albums that can take photos, and no others.
        try need(app.buttons[t("Select All")], "the albums")
        var names: Set<String> = []
        for _ in 0..<4 {
            names.formUnion(try screen().filter { $0.type == .button }.map(\.label))
            try drag(from: CGPoint(x: 0.5, y: 0.75), to: CGPoint(x: 0.5, y: 0.35), hold: 0.2)
        }
        for _ in 0..<4 { try drag(from: CGPoint(x: 0.5, y: 0.35), to: CGPoint(x: 0.5, y: 0.75), hold: 0) }
        let strangers = Pretend.notForImport.filter { stranger in names.contains { $0.hasPrefix(stranger) } }
        check("C2.2", "The list hides smart, shared and synced albums", strangers.isEmpty && sees(t("%lld of %lld selected", 0, 12)),
              strangers.isEmpty ? "12 albums, as it should" : "Shown: \(strangers)")

        try tap(t("Select All"))
        try tap(t("Import"))
        check("C2.4", "A capsule rises right away", seconds: try time(upTo: 10) { try capsule() != nil }, under: 1.5)
        let first = try capsule()?.label ?? ""
        check("C2.4", "… with the album, the percent and «Álbum X de N · … fotos»",
              (1...12).contains { first.contains(position($0, of: 12)) } && first.contains("%"), "«\(first)»")
        check("C2.3", "«Importar» starts the import", !first.isEmpty)

        // Halfway: the grid still scrolls, and nothing else can be touched.
        let cell = try screen().first { $0.type == .button && $0.label.hasPrefix("Amigos") }
        try drag(from: CGPoint(x: 0.5, y: 0.6), to: CGPoint(x: 0.5, y: 0.45), hold: 0.2)
        let moved = try screen().first { $0.type == .button && $0.label.hasPrefix("Amigos") }
        let distance = (cell?.frame.minY ?? 0) - (moved?.frame.minY ?? -999)
        check("C2.5", "The grid still scrolls during the import", distance > 20, "It moved \(Int(distance)) points")
        snap("C2.6", "halfway")
        note("C2.6", "A ring on the one being imported, a check on the finished ones, the rest faded", .review, "Look at «halfway»")

        // Slow only works away from the screen's thread (see the log). Going on
        // without an import would close the Galleries sheet and blame the rest.
        guard isImporting else { throw lost("The import ended before there was time to look") }

        let during = try screen()
        let isLocked = during.contains { $0.label == t("Cancel") && !$0.isEnabled }
        try tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bici'")).firstMatch, "an album during the import")
        try pullSheetDown()
        let isStillThere = isImporting && sees(t("%lld of %lld selected", 12, 12))
        check("C2.7", "The selection, «Cancelar» and the sheet are locked", isLocked && isStillThere,
              "Cancelar off: \(isLocked). Still 12 of 12, after a tap and a pull: \(isStillThere)")
        if let field = during.first(where: { $0.type == .searchField }), let bar = during.first(where: isCapsule) {
            check("C2.8", "The search field isn't on top of the capsule", !field.frame.intersects(bar.frame),
                  "Search field: \(field.frame.integral). Capsule: \(bar.frame.integral)")
        } else {
            note("C2.8", "The search field isn't on top of the capsule", .review, "One of the two wasn't on screen: look at «halfway»")
        }

        // Until it closes by itself.
        var percents: [Int] = [], ending: String?
        let closed = try time(upTo: 90) {
            if let now = try capsule()?.label {
                if let percent = percent(in: now) { percents.append(percent) }
                if now.contains(t("Done")) { ending = now }
            }
            return !isImporting
        }
        check("C2.5", "The percent keeps moving", Set(percents).count >= 4 && percents == percents.sorted(), "Seen: \(percents)")
        let vibrated = try now().senses.felt.contains("success")
        check("C2.9", "At the end the iPhone vibrates and the sheet closes by itself", vibrated && closed != nil, "Vibrated: \(vibrated)")
        if let ending {
            check("C2.9", "… after «Listo · 12 galerías nuevas»", ending.contains(t("%lld new galleries", 12)), "«\(ending)»")
        } else {
            note("C2.9", "… after «Listo · 12 galerías nuevas»", .review, "It lasts 0.8 s and the robot missed it: it's in the recording")
        }

        check("C2.10", "Ten of the new galleries are on for swiping", sees(t("%lld of %lld active for swiping", 10, 12), within: 3))
        snap("C2.10", "galleries")
        let counts = try galleryCounts()
        snap("C2.10", "scrolled")
        note("C2.10", "The line «10 de 12 activas» can be read with the list scrolled", .review, "Look at «scrolled»")
        let wrong = try now().library.albums.filter { $0.count > 0 && !$0.name.isEmpty && !Pretend.notForImport.contains($0.name) }
            .filter { counts[$0.name] != ($0.id == Pretend.home.id ? Pretend.home.count : $0.count) }
        check("C2.10", "… and each one has all its photos", counts.count == 12 && wrong.isEmpty,
              "\(counts.count) galleries. Wrong: \(wrong.map { "\($0.name) \(counts[$0.name] ?? 0) of \($0.count)" })")
        note("C2.10", "… in the colour its check showed", .review, "Compare «halfway» with «galleries»")
    }

    // MARK: - A smaller one, from Manage

    func test2_fromManage() throws {
        covers("C2.11", "C2.12")
        try open(galleries: [Pretend.trip.id], day: Pretend.looseDay)
        try startDeck()
        try openManage()
        try tap(t("Import from Phone"))
        try importAlbums([Pretend.dog.name])
        try needScreen(t("Select Galleries"))
        check("C2.11", "A smaller import from «Seleccionar galerías» works the same", sees(Pretend.dog.name) && sees(t("%lld of %lld selected", 2, 10)))
        try tap(t("Done"))
        try leaveDeck()

        try openGalleries()
        try createGallery("Mar")
        try tap(galleryButton("Mar"), "the circle of «Mar»")
        rest(0.5)
        // The circle is filled with the gallery's colour, around its check.
        let picture = picture()
        let colors = try [Pretend.dog.name, "Mar"].map { name in
            let circle = try need(galleryButton(name), "the circle of «\(name)»").frame
            return picture.color(at: CGPoint(x: circle.minX + 3.5, y: circle.midY))
        }
        snap("C2.12", "two-colours")
        check("C2.12", "A gallery made by hand gets its own colour", difference(colors[0], colors[1]) > 60, "«Perro» \(colors[0]), «Mar» \(colors[1])")
    }

    // MARK: - 60,000 photos

    func test3_leavingHalfway() throws {
        covers("C10.B.3", "C10.B.4", "C12.11")
        try open(.big, isSlow: true)
        try openImport()
        try tap(t("Select All"), within: 60)
        try tap(t("Import"))
        guard try time(upTo: 10, until: { try capsule() != nil }) != nil else { throw lost("The import didn't start") }

        // Out to the Home Screen: iOS shows how it goes. The robot only looks.
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let title = NSPredicate(format: "label CONTAINS %@", t("Importing albums"))
        let isShown = time(upTo: 6) { springboard.descendants(matching: .any).matching(title).firstMatch.exists } != nil
        for second in 1...3 {
            snap("C10.B.3", "outside-\(second)")
            rest(2)
        }
        note("C10.B.3", "Outside Culla, iOS shows «Importando álbumes» and it keeps moving", isShown ? .pass : .review,
             isShown ? "Its progress is on screen: compare the three frames" : "The robot didn't find it: look at the three frames, and at the recording")
        rest(40)
        app.activate()
        guard app.wait(for: .runningForeground, timeout: 10) else { throw lost("«Culla pruebas» didn't come back") }

        let isOver = time(upTo: 60) { !isImporting } != nil
        check("C10.B.4", "Back in Culla the import is done and the sheet closes", isOver)
        guard isOver else { return }
        let counts = try galleryCounts()
        let isWhole = counts.count == 12 && counts.values.allSatisfy { $0 == 5_000 }
        check("C10.B.4", "… and all the new galleries are there with their photos", isWhole, "\(counts)")
        check("C12.11", "A big import left straight away ends complete", isWhole, "12 albums of 5,000 photos")
    }

    func test4_cutShortAndAgain() throws {
        covers("C10.B.1", "C10.B.6")
        try open(.big)
        try openImport()
        try tap(t("Select All"), within: 60)
        let start = Date()
        try tap(t("Import"))
        var percents: [Int] = []
        let isOver = try time(upTo: 180) {
            if let percent = try capsule().flatMap({ percent(in: $0.label) }) { percents.append(percent) }
            return !isImporting
        } != nil
        check("C10.B.1", "60,000 photos import without leaving the app", isOver,
              String(format: "%.0f s in all, %d different percents seen. The exact time is in the [import] line of the log", Date().timeIntervalSince(start), Set(percents).count))

        // Closed in the middle of another one: only whole galleries stay, and doing it again doesn't double them.
        try open(.big, isSlow: true)
        try openImport()
        try tap(t("Select All"), within: 60)
        try tap(t("Import"))
        _ = try time(upTo: 30) { try capsule()?.label.contains(position(4, of: 12)) == true }
        app.terminate()

        try open(nil)
        try openGalleries()
        let left = try galleryCounts()
        check("C10.B.6", "An import cut short leaves whole galleries, never half of one",
              !left.isEmpty && left.count < 12 && left.values.allSatisfy { $0 == 5_000 }, "\(left)")
        try pullSheetDown()
        try openImport()
        try tap(t("Select All"), within: 60)
        try tap(t("Import"))
        _ = time(upTo: 180) { !isImporting }
        let all = try galleryCounts()
        check("C10.B.6", "Importing the rest again works, and nothing is doubled", all.count == 12 && all.values.allSatisfy { $0 == 5_000 }, "\(all)")
    }

    // MARK: - The capsule

    private var isImporting: Bool {
        app.navigationBars[t("Import Albums")].exists || app.staticTexts[t("Import Albums")].exists
    }

    private func openImport() throws {
        try openGalleries()
        try tap(t("New Gallery"))
        try tap(t("Import from Phone"))
        try needScreen(t("Import Albums"))
    }

    /// The whole capsule is one thing for VoiceOver: its name, percent and count.
    private func isCapsule(_ seen: Seen) -> Bool {
        seen.label.contains("%") || seen.label.contains(t("%lld new galleries", 12))
    }

    private func capsule() throws -> Seen? { try screen().first(where: isCapsule) }

    private func percent(in label: String) -> Int? {
        guard let sign = label.firstIndex(of: "%") else { return nil }
        let digits = label[..<sign].reversed().drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(String(digits.reversed()))
    }

    /// «Álbum 4 de 12», the start of the capsule's second line.
    private func position(_ album: Int, of count: Int) -> String {
        t("Album %lld of %lld · %@ of %@ photos", album, count, "", "").components(separatedBy: " · ")[0]
    }
}
