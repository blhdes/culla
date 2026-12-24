//
//  Steps.swift
//  CullaUITests
//
//  Getting around Culla: the ways in and out of each screen.
//

import XCTest

extension SandboxCase {
    var startButton: XCUIElement { app.buttons["home.start"] }
    var counter: XCUIElement { app.staticTexts["swipe.counter"] }

    /// Waits for a screen by its title.
    func needScreen(_ title: String, within seconds: TimeInterval = 8) throws {
        step = "waiting for the screen «\(title)»"
        guard time(upTo: seconds, until: { app.navigationBars[title].exists || app.staticTexts[title].exists }) != nil else {
            throw lost("The screen «\(title)» never showed")
        }
    }

    // MARK: - Home

    func waitForHome(within seconds: TimeInterval = 30) throws {
        try need(startButton, "Home", within: seconds)
    }

    func openSettings() throws {
        try tap(app.buttons["home.settings"], "the settings button", within: 30)
        try needScreen(t("Settings"))
    }

    func openGalleries() throws {
        try waitForHome()
        try tap(t("Galleries"))
        try need(app.buttons["galleries.stats"], "the Galleries sheet")
    }

    func openCalendar() throws {
        try waitForHome()
        try tap(app.buttons["home.pickDay"], "«\(t("Pick a day"))»")
        try needScreen(t("Pick a Date"))
    }

    /// In the calendar, with that day on screen.
    func tapDay(_ date: Date) throws {
        let name = date.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(words.locale))
        try tap(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch, "«\(name)»")
    }

    /// The big title of Home: where the session starts.
    var startTitle: String { app.buttons["home.startTitle"].firstMatch.label }
    /// The line under it: the date, and how many are left.
    var startDetails: String { app.staticTexts["home.startDetails"].firstMatch.label }
    var timeline: XCUIElement { app.descendants(matching: .any)["home.timeline"].firstMatch }
    func preset(_ name: String) -> XCUIElement { app.buttons["home.preset.\(name)"].firstMatch }

    func openAlbums() throws {
        try waitForHome()
        try tap(app.buttons["home.albumFilter"], "the album filter")
        try needScreen(t("Albums"))
    }

    /// Leaves Home filtered by one album.
    func choose(album: String) throws {
        try openAlbums()
        try tapInList(album)
        try waitForHome()
        // Those words are only there without an album.
        guard isGone(t("Filter by album")) else { throw lost("«\(album)» wasn't picked") }
        rest(0.5)
    }

    /// Sets the timer on Home. «2 min» opens over the start button, which used to take its touch.
    func setTimer(minutes: Int) throws {
        try tap(t("Timer"))
        let row = try need(app.buttons[t("%lld min", minutes)].firstMatch, "«\(minutes) min»")
        rest(0.5)
        try tap(row, "«\(minutes) min»")
        guard isGone(t("%lld min", 10), within: 3) else { throw lost("The timer's menu didn't close: something under it took the touch") }
    }

    /// The ✕ of the album on Home: back to all the photos.
    func clearAlbum() throws {
        step = "tapping the ✕ of the album"
        let row = try need(app.buttons["home.albumFilter"].firstMatch, "the album on Home").frame
        try stayInFront()
        // It's a button inside another one, so it may not be there on its own.
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: row.maxX - 27, dy: row.midY)).tap()
        guard sees(t("Filter by album"), within: 5) else { throw lost("The ✕ didn't take the album off") }
    }

    func openTrash() throws {
        try tap(app.buttons["home.trash"], "the trash button", within: 15)
        try needScreen(t("Dismissed Photos"))
    }

    /// Cullaing, This Day or Duplicates, at the bottom of Home.
    func choose(mode: String) throws {
        // Not the start button: «Duplicados» doesn't have it, and in «Este día» it's called the same.
        try need(app.buttons["home.settings"], "Home", within: 30)
        try tap(app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != 'home.start'", mode)).firstMatch, "«\(mode)»")
    }

    /// Closes a sheet that has no button for it, pulling it down from its top.
    func pullSheetDown() throws {
        step = "closing the sheet"
        try drag(from: CGPoint(x: 0.5, y: 0.1), to: CGPoint(x: 0.5, y: 0.95), speed: 1_500, hold: 0)
    }

    // MARK: - The deck

    func startDeck(within seconds: TimeInterval = 20) throws {
        try waitForHome()
        try tap(startButton, "the start button")
        try need(counter, "the first card", within: seconds)
    }

    func leaveDeck() throws {
        try tap(app.buttons["swipe.back"], "the back button")
        try waitForHome()
    }

    func openManage() throws {
        try tap(t("Manage"))
        try needScreen(t("Select Galleries"))
    }

    // MARK: - Insights

    /// From Home. The card at the top of the Galleries sheet opens it.
    func openInsights() throws {
        try openGalleries()
        try tap(app.buttons["galleries.stats"], "the card at the top of Galerías")
        try needScreen(t("Insights"))
    }

    func closeInsights() throws {
        try tap(t("Done"))
        try need(app.buttons["galleries.stats"], "the Galleries sheet")
        rest(0.5)
        try pullSheetDown()
        try waitForHome()
    }

    // MARK: - Settings

    /// Turns a switch of Settings on or off.
    func flip(_ title: String) throws {
        let row = try reveal(app.switches[title].firstMatch, "the switch «\(title)»")
        let before = row.value as? String
        // Tapping the words of the row does nothing, only the switch itself.
        let handle = row.switches.firstMatch
        if handle.exists { handle.tap() }
        if row.value as? String == before {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: row.frame.maxX - 28, dy: row.frame.midY)).tap()
        }
        guard time(upTo: 3, until: { row.value as? String != before }) != nil else { throw lost("The switch «\(title)» didn't move") }
    }

    // MARK: - Duplicates

    /// Home → Duplicados → one photo, and waits for the first pair, or for the end if there's none.
    func startSweep(from photo: String) throws {
        try choose(mode: t("Duplicates"))
        try tap(app.buttons[t("Sweep")], "the button for looking for duplicates")
        try pickForSweep(photo)
    }

    func pickForSweep(_ photo: String) throws {
        try tap(app.cells["sandbox.pick.\(photo)"], "the photo \(photo) in the picker")
        step = "waiting for the duplicates of \(photo)"
        let isReady = time(upTo: 40) { app.buttons[t("Skip")].exists || sees(t("No duplicates found")) } != nil
        guard isReady else { throw lost("Looking for duplicates never ended") }
    }

    // MARK: - iOS's questions

    /// Answers the pretend «Culla quiere acceder a tus fotos»: `full`, `limited` or `none`.
    func answerAccess(_ answer: String) throws {
        let question = try need(app.alerts.firstMatch, "the question about photo access", within: 15)
        let words = ["full": "Permitir acceso completo", "limited": "Limitar el acceso…", "none": "No permitir"]
        // iOS puts each button inside another with the same name.
        let known = question.buttons["sandbox.access.\(answer)"].firstMatch
        try tap(known.exists ? known : question.buttons[words[answer] ?? answer].firstMatch, "the answer about photo access")
    }

    /// Answers the pretend «¿Permitir que «Culla pruebas» elimine…?».
    func answerDelete(_ allow: Bool) throws {
        let question = try need(app.alerts.firstMatch, "iOS's question before deleting", within: 10)
        let known = question.buttons[allow ? "sandbox.delete.allow" : "sandbox.delete.deny"].firstMatch
        try tap(known.exists ? known : question.buttons[allow ? "Eliminar" : "No permitir"].firstMatch, "iOS's answer")
    }

    /// Goes to the Home Screen and comes back, as if someone looked at another app.
    func leaveAndComeBack(after seconds: TimeInterval = 1.5) throws {
        step = "leaving Culla and coming back"
        try stayInFront()
        XCUIDevice.shared.press(.home)
        rest(seconds)
        app.activate()
        guard app.wait(for: .runningForeground, timeout: 10) else { throw lost("«Culla pruebas» didn't come back") }
    }
}
