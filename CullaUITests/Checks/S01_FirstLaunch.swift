//
//  S01_FirstLaunch.swift
//  CullaUITests
//
//  Section 1 of the list: the photo permission, Home, and the tour.
//

import XCTest

final class S01_FirstLaunch: SandboxCase {
    private let stops = ["Pick a day", "Make a gallery", "Start swiping"]
    private let cards = [
        "Spin the wheel, or tap it for the calendar. Culla starts from that day.",
        "Galleries are where photos land when you swipe right. Tap Galleries to make your first one.",
        "Tap Start. The first photos show you how each swipe works.",
    ]

    // MARK: - As a new user, from the permission to the first photo

    func test1_theTourFromEndToEnd() throws {
        covers("C1.1", "C1.2", "C1.3", "C1.4", "C1.5", "C1.6", "C1.8", "C1.10")
        try open(access: "ask", asNewUser: true)
        try answerAccess("full")
        let toHome = time(upTo: 30) { startButton.exists }
        check("C1.1", "After allowing photo access, Home appears without a long frozen splash", seconds: toHome, under: 4)
        let toTour = time(upTo: 8) { isAt(0) }
        check("C1.2", "The tour fades in once, about a second after Home", seconds: toTour, under: 3.5)

        // First stop: the wheel works under the dim, and so does «Siguiente».
        snap("C1.4", "stop-1")
        var inSpanish = [sees(t(cards[0]))]
        check("C1.10", "«Saltar» and the big button are buttons for VoiceOver",
              app.buttons[t("Skip")].exists && app.buttons[t("Next")].exists)
        // The year's: any earlier one is there, and later ones aren't.
        let wheels = app.datePickers.firstMatch.pickerWheels
        try need(wheels.firstMatch, "the date wheel")
        let wheel = wheels.element(boundBy: wheels.count - 1)
        let before = wheel.value as? String
        wheel.swipeDown()
        let hasTurned = time(upTo: 3) { (wheel.value as? String) != before } != nil
        try tap(app.buttons[t("Next")], "«\(t("Next"))»")
        let toSecond = time(upTo: 5) { isAt(1) }
        check("C1.3", "The date wheel turns during the tour", hasTurned, "From \(before ?? "?") to \(wheel.value as? String ?? "?")")
        check("C1.3", "«Siguiente» answers at once", seconds: toSecond, under: 1.5)

        // Second stop: a first gallery, from the real button.
        rest(0.6)
        snap("C1.4", "stop-2")
        inSpanish.append(sees(t(cards[1])))
        try openGalleries()
        inSpanish.append(sees(t("Tap + to create a gallery or import an iPhone album."), within: 2))
        snap("C1.5", "banner")
        try createGallery("Mar")
        inSpanish.append(sees(t("Done!"), within: 3))
        try tap(t("Continue"))
        let isBack = time(upTo: 5) { isAt(2) && !app.buttons["galleries.stats"].exists } != nil
        check("C1.5", "«Continuar» closes the sheet and the tour is on «Empieza a deslizar»", isBack)

        // Third stop: the real start button.
        rest(0.6)
        snap("C1.4", "stop-3")
        inSpanish.append(sees(t(cards[2])))
        check("C1.4", "The tour has its three stops", isAt(2), "\(stops.map { t($0) }.joined(separator: " → ")). Look at the dots in the frames")
        check("C1.8", "Every card is in Spanish", !inSpanish.contains(false), "Titles, texts and the banner in Galerías")
        check("C1.2", "It never jumps back to the first card", !isAt(0))
        try startDeck()
        check("C1.6", "The real «Empezar con Culla» starts the session and the tour is gone", counter.exists && !isAt(2))

        // The guide comes a second after the first card. One tap clears it.
        rest(1.5)
        snap("C1.6", "guide")
        spot(CGPoint(x: 0.5, y: 0.8)).tap()
        rest(0.5)
        let earlier = try now().senses
        try sortCard(of: 1)
        let said = try now(until: { !$0.senses.said(since: earlier).isEmpty }).senses.said(since: earlier)
        check("C1.5", "… and the new gallery is in the panel when you start", said.contains("→ Mar"), "Culla said: \(said)")
    }

    private func isAt(_ stop: Int) -> Bool { app.staticTexts[t(stops[stop])].exists }

    // MARK: - Again, from Settings

    func test2_restartAndSkip() throws {
        covers("C1.9", "C1.11")
        try open(asNewUser: true)
        try waitForHome()
        guard time(upTo: 8, until: { isAt(0) }) != nil else { throw lost("The tour never came up") }
        try tap(app.buttons[t("Skip")], "«\(t("Skip"))»")

        try openSettings()
        let haptics = try reveal(app.switches[t("Haptics")], "the vibration switch")
        check("C1.11", "«Respuesta háptica» is on from the start", haptics.value as? String == "1")

        // Saltar ends it at each of the three stops.
        for stop in 0..<3 {
            try tap(reveal(app.buttons[t("Restart tutorial")], "«\(t("Restart tutorial"))»"), "«\(t("Restart tutorial"))»")
            let isBack = time(upTo: 8) { isAt(0) } != nil
            check("C1.9", "«Reiniciar tutorial» shows the tour again (\(stop + 1) of 3)", isBack)
            guard isBack else { return }
            for next in 0..<stop {
                try tap(app.buttons[t("Next")], "«\(t("Next"))»")
                _ = time(upTo: 5) { isAt(next + 1) }
            }
            try tap(app.buttons[t("Skip")], "«\(t("Skip"))»")
            check("C1.9", "«Saltar» ends it at «\(t(stops[stop]))»", time(upTo: 3) { !isAt(stop) } != nil && startButton.isHittable)
            if stop < 2 { try openSettings() }
        }
    }

    // MARK: - Can it be read?

    func test3_theCardInLightAndDark() throws {
        covers("C1.7")
        for look in ["light", "dark"] {
            try open(asNewUser: true, settings: ["appColorScheme": look])
            try waitForHome()
            guard time(upTo: 8, until: { isAt(0) }) != nil else { throw lost("The tour never came up") }
            rest(1)
            snap("C1.7", "tour-\(look)")
            audit("C1.7", "The card's text is easy to read (\(look))", [.contrast])
        }
    }

    // MARK: - Without access to the photos

    func test4_noAccess() throws {
        covers("C1.13")
        for (access, title) in [("none", "Photo access required"), ("limited", "Limited photo access")] {
            try open(access: access)
            let isExplained = sees(t(title), within: 15)
            snap("C1.13", access)
            check("C1.13", "With access «\(access)», Culla explains it", isExplained)
            guard isExplained else { continue }
            // The button opens the iPhone's Settings. The robot only looks, and comes back.
            // (Home's gear says «Ajustes» too, but that one opens Culla's.)
            let inTheBanner = NSPredicate(format: "label == %@ AND identifier != 'home.settings'", t("Settings"))
            try tap(access == "none" ? app.buttons[t("Open Settings")] : app.buttons.matching(inTheBanner).firstMatch, "the button to Settings")
            let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
            let isThere = settings.wait(for: .runningForeground, timeout: 8)
            check("C1.13", "… and its button opens the iPhone's Settings (\(access))", isThere)
            app.activate()
        }
    }
}
