//
//  DeviceChecks.swift
//  CullaUITests
//
//  The automatable part of the fresh-install test pass (vault:
//  Projects/Culla/Phases/fresh-install-test-pass.md), run on the iPhone by
//  scripts/device-test/device-test.sh (never the simulator). Each check
//  carries the checklist ID it answers (C1.4 = section 1, fourth box;
//  C10.Q5.2 = section 10, Part Q5, second box) and ends in the `checks`
//  attachment the report reads. A failed check is written down and the run
//  goes on.
//
//  Never deletes, sorts or favourites a photo, and never creates a gallery:
//  the deck is crossed with double-tap skips (they count in Insights as
//  skips). Settings it changes are put back. The photo-access block
//  (test11) resets Culla's photo permission and gives full access back; it
//  only runs when asked for (`device-test.sh --go 11`).
//

import XCTest

nonisolated final class DeviceChecks: XCTestCase {

    private let allowFull = ["Permitir acceso completo", "Allow Full Access"]
    private let deny = ["No permitir", "Don’t Allow", "Don't Allow"]

    // MARK: Section 1. First launch (after --fresh) and the tour

    @MainActor
    func test01_firstLaunch() throws {
        let app = launch(freshLog: true)
        let prompted = tapSystemButton(allowFull, timeout: 10)
        let allowedAt = Date()
        let homeShown = app.buttons["home.start"].waitForExistence(timeout: 30)
        let homeSeconds = Date().timeIntervalSince(allowedAt)

        guard prompted else {
            record("C1.1", "After allowing photo access, Home appears without a long frozen splash", .skip,
                   "No photo prompt: Culla wasn't freshly installed. Run `device-test.sh --go --fresh` for this block.")
            record("C1.2", "The tour fades in once, about a second after Home", .skip, "Needs --fresh (the tour test below covers the rest)")
            app.terminate()
            attachResults("C1-first")
            return
        }
        check("C1.1", "After allowing photo access, Home appears without a long frozen splash",
              homeShown && homeSeconds < 4, String(format: "Home after %.1f s", homeSeconds))

        let shownAt = Date()
        let welcome = app.staticTexts["Te damos la bienvenida a Culla"]
        let firstStop = app.staticTexts["Elige un día"]
        let appeared = firstStop.waitForExistence(timeout: 6) || welcome.exists
        let delay = Date().timeIntervalSince(shownAt)
        snap("C1.2", "tour-first")
        check("C1.2", "The tour fades in once, about a second after Home",
              appeared && delay > 0.3 && delay < 3.5, String(format: "Tour after %.1f s", delay))
        walkTour(app)
        app.terminate()
        attachResults("C1-first")
    }

    @MainActor
    func test02_tour() throws {
        let app = launch()
        guard restartTutorial(in: app) else {
            record("C1.9", "Ajustes → Reiniciar tutorial shows the tour again", .fail, "The tour didn't come back")
            app.terminate()
            attachResults("C1-tour")
            return
        }
        record("C1.9", "Ajustes → Reiniciar tutorial shows the tour again", .pass)
        walkTour(app)

        // Saltar ends it at any stop: the second one this time.
        if restartTutorial(in: app) {
            tapTourNext(app)
            let skip = app.buttons["Saltar"]
            if skip.waitForExistence(timeout: 3) { skip.tap() }
            settle(1.5)
            check("C1.9", "… and Saltar ends it at any stop (tried at the second)",
                  !app.staticTexts["Crea una galería"].exists && !app.staticTexts["Empieza a deslizar"].exists)
        }
        app.terminate()

        // Light and dark: the card text, with Apple's contrast audit.
        for look in ["light", "dark"] {
            let themed = launch(arguments: ["-appColorScheme", look])
            if restartTutorial(in: themed) {
                snap("C1.7", "tour-\(look)")
                audit("C1.7", "Tour card: contrast (\(look))", in: themed, types: [.contrast])
                let skip = themed.buttons["Saltar"]
                if skip.exists { skip.tap() }
            }
            themed.terminate()
        }
        attachResults("C1-tour")
    }

    /// The three stops, how fast they answer, and the real Start button.
    @MainActor
    private func walkTour(_ app: XCUIApplication) {
        let welcome = app.buttons["Enséñame"]
        if welcome.exists { welcome.tap(); settle(0.6) }

        let stops = ["Elige un día", "Crea una galería", "Empieza a deslizar"]
        var reached: [String] = []
        var latencies: [String] = []
        guard app.staticTexts[stops[0]].waitForExistence(timeout: 6) else {
            record("C1.4", "The tour has 3 stops with dots", .fail, "The first stop never showed")
            return
        }
        reached.append(stops[0])
        snap("C1.4", "stop-1")
        check("C1.10", "With VoiceOver, Saltar and the big button are buttons",
              app.buttons["Saltar"].exists && app.buttons["Siguiente"].exists,
              "Saltar: \(app.buttons["Saltar"].exists), Siguiente: \(app.buttons["Siguiente"].exists)")

        for index in 1..<stops.count {
            let tappedAt = Date()
            tapTourNext(app)
            if app.staticTexts[stops[index]].waitForExistence(timeout: 3) {
                latencies.append(String(format: "%.2f s", Date().timeIntervalSince(tappedAt)))
                reached.append(stops[index])
                settle(0.8)
                snap("C1.4", "stop-\(index + 1)")
            } else {
                latencies.append("no answer")
                break
            }
        }
        settle(1.5)
        let jumpedBack = app.staticTexts[stops[0]].exists && reached.count > 1
        check("C1.4", "The tour has 3 stops (Elige un día, Crea una galería, Empieza a deslizar)",
              reached.count == 3, "Reached: \(reached.joined(separator: " → "))")
        check("C1.3", "Siguiente responds at once during the tour",
              !latencies.contains("no answer") && latencies.allSatisfy { (Double($0.dropLast(2)) ?? 9) < 1.0 },
              "Next stop after: \(latencies.joined(separator: ", "))")
        check("C1.2", "It never jumps back to the first card", !jumpedBack)
        check("C1.8", "Every card is in Spanish", reached.count == 3, "All three titles found in Spanish")

        guard reached.count == 3 else { return }
        let start = app.buttons["home.start"]
        start.tap()
        let sessionStarted = app.buttons["swipe.back"].waitForExistence(timeout: 15)
        settle(1)
        check("C1.6", "At Empieza a deslizar, the real Empezar con Culla starts the session and the tour is gone",
              sessionStarted && !app.staticTexts["Empieza a deslizar"].exists)
        if sessionStarted { app.buttons["swipe.back"].tap(); settle(1) }
    }

    // MARK: Section 3. Home and calendar

    @MainActor
    func test03_homeCalendar() throws {
        let app = launch()
        guard app.buttons["home.start"].waitForExistence(timeout: 30) else {
            record("C3.1", "Home", .fail, "Home never appeared")
            attachResults("C3")
            return
        }
        settle(1.5)
        snap("C3.8", "home")

        let opened = openCalendar(in: app)
        if opened {
            let headers = weekdayHeaders(in: app)
            check("C3.1", "The calendar starts weeks on Monday, and the weekday headers match",
                  headers.first == "LUN", "Headers: \(headers.joined(separator: " "))")
            snap("C3.1", "calendar-open")
            // Fast scroll, then look for grey tiles that stay.
            for _ in 0..<4 { app.swipeDown(velocity: .fast) }
            settle(1.5)
            snap("C3.2", "after-fast-scroll")
            record("C3.2", "Scroll fast: no grey tiles stay stuck", .review, "Look at after-fast-scroll")
        } else {
            record("C3.1", "The calendar starts weeks on Monday", .fail, "Couldn't open the calendar")
        }
        app.terminate()

        // Quit and reopen: the calendar still opens fast.
        let again = launch()
        _ = again.buttons["home.start"].waitForExistence(timeout: 30)
        settle(1)
        let tappedAt = Date()
        let reopened = openCalendar(in: again)
        let seconds = Date().timeIntervalSince(tappedAt)
        settle(0.6)
        snap("C3.4", "calendar-relaunch")
        check("C3.4", "Quit and reopen Culla: the calendar is still fast", reopened && seconds < 1.5,
              String(format: "Calendar on screen after %.2f s (look at the frame for grey tiles)", seconds))
        again.terminate()

        // Este día: today's date.
        let thisDay = launch()
        _ = thisDay.buttons["home.start"].waitForExistence(timeout: 30)
        let modeButton = thisDay.buttons["Este día"]
        if modeButton.waitForExistence(timeout: 5) {
            modeButton.tap()
            settle(1.5)
            snap("C3.7", "este-dia")
            let day = Calendar.current.component(.day, from: Date())
            let month = Date().formatted(.dateTime.month(.wide).locale(Locale(identifier: "es_ES")))
            let showsToday = thisDay.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", month)).count > 0
                && thisDay.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "\(day)")).count > 0
            check("C3.7", "Este día shows today's date", showsToday, "Looked for \(day) and \(month)")
        } else {
            record("C3.7", "Este día shows today's date", .fail, "No Este día mode button")
        }
        thisDay.terminate()
        attachResults("C3")
    }

    // MARK: Section 4. Galleries panel setting, haptics switch

    @MainActor
    func test04_settings() throws {
        let app = launch()
        guard openSettings(in: app) else {
            record("C4.P1", "Ajustes → Apariencia → Panel de galerías", .fail, "Settings didn't open")
            attachResults("C4")
            return
        }
        let haptics = scrollTo(app.switches["Respuesta háptica"], in: app)
        check("C1.11", "Ajustes → Respuesta háptica shows ON (the vibration is yours to feel)",
              haptics?.value as? String == "1", "Switch value: \(haptics?.value ?? "not found")")

        let right = "Desliza a la derecha para clasificar y a la izquierda para descartar"
        let left = "Desliza a la izquierda para clasificar y a la derecha para descartar"
        let startedLeft = app.staticTexts[left].exists
        tapChip("Derecha", in: app)
        let rightShown = app.staticTexts[right].waitForExistence(timeout: 2)
        snap("C4.P1", "panel-right")
        tapChip("Izquierda", in: app)
        let leftShown = app.staticTexts[left].waitForExistence(timeout: 2)
        snap("C4.P1", "panel-left")
        check("C4.P1", "Panel de galerías shows Derecha / Izquierda, and the line under it changes",
              rightShown && leftShown, "Right line: \(rightShown), left line: \(leftShown)")
        tapChip(startedLeft ? "Izquierda" : "Derecha", in: app)
        app.terminate()
        attachResults("C4")
    }

    // MARK: Section 8. Insights

    @MainActor
    func test08_insights() throws {
        let app = launch()
        guard app.buttons["home.start"].waitForExistence(timeout: 30) else {
            record("C8.1", "Insights", .fail, "Home never appeared")
            attachResults("C8")
            return
        }
        app.buttons["Galerías"].tap()
        let stats = app.buttons["galleries.stats"]
        guard stats.waitForExistence(timeout: 8) else {
            record("C8.1", "The chart shows exactly 7 days, ending today", .fail, "No stats header in Galerías")
            attachResults("C8")
            return
        }
        stats.tap()
        settle(2)
        snap("C8.1", "insights-top")
        record("C8.1", "The chart shows exactly 7 days, ending today", .review, "Count the bars in insights-top")
        let storage = scrollTo(app.staticTexts["Almacenamiento"], in: app)
        snap("C8.2", "insights-storage")
        check("C8.2", "Almacenamiento opens without crashing", app.state == .runningForeground,
              storage == nil ? "Culla is running; no Almacenamiento panel (it shows once photos were deleted)" : "Panel on screen")
        app.terminate()
        attachResults("C8")
    }

    // MARK: Section 9 (and the panel lines of section 4). Languages

    @MainActor
    func test09_languages() throws {
        let languages: [(code: String, region: String, settings: String, line: String)] = [
            ("en", "US", "Settings", "Swipe right to sort, left to dismiss"),
            ("de", "DE", "Einstellungen", "Nach rechts wischen zum Sortieren, nach links zum Verwerfen"),
        ]
        var problems: [String] = []
        for item in languages {
            let app = launch(language: item.code, region: item.region, arguments: ["-swipePanelEdge", "right"])
            guard app.buttons["home.start"].waitForExistence(timeout: 30) else {
                problems.append("\(item.code): no Home")
                app.terminate()
                continue
            }
            settle(1.5)
            snap("C9.1", "home-\(item.code)")
            audit("C9.1", "Home in \(item.code): clipped text", in: app, types: [.textClipped])
            if openSettings(in: app, done: ["Done", "Fertig"]) {
                if scrollTo(app.staticTexts[item.line], in: app) == nil {
                    problems.append("\(item.code): panel line missing")
                }
                snap("C4.P10", "settings-\(item.code)")
                audit("C4.P10", "Settings in \(item.code): clipped text", in: app, types: [.textClipped])
            } else {
                problems.append("\(item.code): Settings didn't open")
            }
            app.terminate()
        }
        check("C4.P10", "English, then German: the panel setting and its two lines are translated",
              problems.isEmpty, problems.isEmpty ? "Lines found in en and de. \"Already in X\": see Translations." : problems.joined(separator: "; "))
        record("C9.1", "English, then German: summary, swipe hint, sweep, chart and \"Untitled\" translated", .review,
               "Screens and the clipped-text audit here; the catalog check in Translations")
        attachResults("C9")
    }

    // MARK: Section 10. Part F (freed space), Q (clutter chip), Q5 (clutter deck), Home wall

    @MainActor
    func test10_freedSpace() throws {
        let app = launch()
        guard app.buttons["home.start"].waitForExistence(timeout: 30) else {
            record("C10.F1", "Freed space line", .fail, "Home never appeared")
            attachResults("C10-F")
            return
        }
        // Read-only: whatever is already in Culla's trash.
        let trash = app.buttons["home.trash"]
        guard trash.waitForExistence(timeout: 4) else {
            record("C10.F1", "Fotos descartadas: «Al borrar liberas …» fades in above the buttons", .skip,
                   "Culla's trash is empty: dismiss a few photos first (by hand), then --go 10")
            app.terminate()
            attachResults("C10-F")
            return
        }
        trash.tap()
        let frees = app.staticTexts["trash.frees"]
        let shownAt = Date()
        let appeared = frees.waitForExistence(timeout: 5)
        let total = frees.exists ? frees.label : ""
        snap("C10.F1", "trash")
        check("C10.F1", "Fotos descartadas: «Al borrar liberas …» fades in above the buttons", appeared,
              appeared ? String(format: "\"%@\" after %.1f s", total, Date().timeIntervalSince(shownAt)) : "No line (iOS 27 only; hides if any size is unknown)")

        let photos = app.buttons.matching(identifier: "trash.photo")
        if appeared, photos.count >= 2 {
            photos.element(boundBy: 0).tap()
            photos.element(boundBy: 1).tap()
            settle(1.5)
            let selected = frees.exists ? frees.label : ""
            snap("C10.F2", "two-selected")
            photos.element(boundBy: 0).tap()
            photos.element(boundBy: 1).tap()
            settle(1.5)
            let back = frees.exists ? frees.label : ""
            check("C10.F2", "Select 2 photos: the number drops to those two; deselect: back to the total",
                  selected != total && back == total, "All: \(total) · two: \(selected) · after: \(back)")
        }
        app.terminate()
        attachResults("C10-F")
    }

    @MainActor
    func test10_clutterChip() throws {
        // The switch is on by default.
        let app = launch()
        if openSettings(in: app) {
            let toggle = scrollTo(app.switches["Marcar fotos prescindibles"], in: app)
            check("C10.Q.7", "Ajustes → Interfaz → «Marcar fotos prescindibles» is on by default",
                  toggle?.value as? String == "1", "Value: \(toggle?.value ?? "not found")")
        }
        app.terminate()

        // A normal deck: which cards get a chip, and what it says.
        let deck = launch()
        var seen: [String] = []
        if startSession(in: deck) {
            for index in 0..<15 {
                let counter = deck.staticTexts["swipe.counter"]
                guard counter.waitForExistence(timeout: 8) else { break }
                settle(1.2) // chips are checked two cards ahead; give the first one time
                let chip = deck.descendants(matching: .any)["swipe.chip"]
                if chip.exists {
                    seen.append("#\(index + 1) \(chip.label)")
                    snap("C10.Q.1", "chip-\(index + 1)")
                }
                skip(deck)
            }
        }
        record("C10.Q.1", "Screenshots, documents, low-quality and dirty-lens shots get their chip", .review,
               seen.isEmpty ? "No chip in 15 cards: try a day with screenshots (--go 10 after picking it)" : "Chips: \(seen.joined(separator: ", ")). Look at the frames.")
        deck.terminate()

        // Off: no chips at all.
        let off = launch(arguments: ["-showsClutterChip", "NO"])
        var chipsWhileOff = 0
        if startSession(in: off) {
            for _ in 0..<8 {
                settle(1.2)
                if off.descendants(matching: .any)["swipe.chip"].exists { chipsWhileOff += 1 }
                skip(off)
            }
        }
        check("C10.Q.7", "Turned off: no chips in the deck", chipsWhileOff == 0, "\(chipsWhileOff) chips in 8 cards")
        off.terminate()
        attachResults("C10-Q")
    }

    @MainActor
    func test10_clutterDeck() throws {
        // Free user: the row is there with a Pro badge. Not tapped: the
        // paywall would crash while RevenueCat is left unconfigured.
        let free = launch(arguments: ["-DeviceTestFreeUser", "YES"])
        if openAlbumPicker(in: free) {
            let row = free.buttons.containing(NSPredicate(format: "label CONTAINS 'Prescindibles'")).firstMatch
            let badge = row.exists && row.label.contains("Pro")
            snap("C10.Q5.1", "free-picker")
            check("C10.Q5.1", "As a free user: «Prescindibles» under Favoritos with a 🔒 Pro badge", row.exists && badge,
                  "Row: \"\(row.exists ? row.label : "not found")\". Tapping it (the paywall) is skipped: RevenueCat isn't configured, it would crash")
        }
        free.terminate()

        // Pro (everyone today): pick it, start, look at the cards.
        let app = launch()
        guard openAlbumPicker(in: app) else {
            record("C10.Q5.2", "As Pro: no badge; the album row says ✨ Prescindibles ✕", .fail, "No album list")
            attachResults("C10-Q5")
            return
        }
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Prescindibles'")).firstMatch
        row.tap()
        settle(1.5)
        let filter = app.buttons["home.albumFilter"]
        check("C10.Q5.2", "As Pro: the list closes and the album row says ✨ Prescindibles ✕",
              filter.exists && filter.label.contains("Prescindibles") && app.buttons["home.albumClear"].exists,
              "Row: \"\(filter.exists ? filter.label : "?")\"")
        snap("C10.Q5.3", "wall-clutter")
        record("C10.Q5.3", "The photo wall behind Home keeps showing your photos", .review, "Look at wall-clutter")

        let start = app.buttons["home.start"]
        start.tap()
        let searching = app.staticTexts["Buscando fotos prescindibles…"].waitForExistence(timeout: 4)
        snap("C10.Q5.4", "searching")
        let firstCard = app.staticTexts["swipe.counter"].waitForExistence(timeout: 45)
        check("C10.Q5.4", "While it looks: «Buscando fotos prescindibles…», then the first card",
              firstCard, "Search screen seen: \(searching). First card: \(firstCard)")

        var withChip = 0
        var counters: [String] = []
        if firstCard {
            for index in 0..<5 {
                let counter = app.staticTexts["swipe.counter"]
                guard counter.waitForExistence(timeout: 30) else { break }
                settle(1)
                counters.append(counter.label)
                if app.descendants(matching: .any)["swipe.chip"].exists { withChip += 1 }
                snap("C10.Q5.5", "card-\(index + 1)")
                skip(app)
            }
        }
        check("C10.Q5.5", "Every card is clutter, with its chip", withChip == counters.count && withChip > 0,
              "\(withChip) of \(counters.count) cards had a chip")
        check("C10.Q5.6", "The counter reads «3 / 9+» while it keeps searching",
              counters.contains { matches($0, #"^\d+ / \d+\+$"#) }, "Counters: \(counters.joined(separator: ", "))")

        if app.buttons["swipe.back"].exists { app.buttons["swipe.back"].tap() }
        settle(1.5)
        let clear = app.buttons["home.albumClear"]
        if clear.waitForExistence(timeout: 5) { clear.tap() }
        settle(1)
        check("C10.Q5.11", "Tap ✕ on the album row: back to «Todas las fotos»",
              app.buttons["home.albumFilter"].label.contains("Todas las fotos"))
        app.terminate()

        // The Home wall for Favoritos and «Desde la primera foto» (ecc72a4).
        for (album, name) in [("Favoritos", "favoritos"), ("Desde la primera foto", "primera-foto")] {
            let wall = launch()
            if openAlbumPicker(in: wall) {
                let pick = wall.buttons.containing(NSPredicate(format: "label CONTAINS %@", album)).firstMatch
                if pick.exists {
                    pick.tap()
                    settle(2.5)
                    snap("C10.W", "wall-\(name)")
                    let clear = wall.buttons["home.albumClear"]
                    if clear.exists { clear.tap() }
                }
            }
            wall.terminate()
        }
        record("C10.W", "Home photo wall shows photos for Favoritos and «Desde la primera foto»", .review,
               "Look at wall-favoritos and wall-primera-foto")
        attachResults("C10-Q5")
    }

    // MARK: Section 1, last box. No photo access (asked for: --go 11)

    @MainActor
    func test11_photoAccess() throws {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .photos)
        app.launchArguments = spanish()
        app.launch()
        let denied = tapSystemButton(deny, timeout: 10)
        let openSettings = app.buttons["Abrir Ajustes"]
        let screen = openSettings.waitForExistence(timeout: 8)
        snap("C1.12", "no-access")
        var settingsOpened = false
        if screen {
            openSettings.tap()
            settingsOpened = XCUIApplication(bundleIdentifier: "com.apple.Preferences").wait(for: .runningForeground, timeout: 6)
        }
        check("C1.12", "Photo access denied: the no-access screen looks right and its button opens iOS Settings",
              denied && screen && settingsOpened, "Denied: \(denied), screen: \(screen), Settings opened: \(settingsOpened)")

        // Give full access back.
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        let granted = tapSystemButton(allowFull, timeout: 10)
        check("C1.12", "… then full access again", granted && app.buttons["home.start"].waitForExistence(timeout: 30),
              granted ? "" : "⚠️ Give Culla full access by hand: Ajustes → Culla → Fotos → Acceso completo")
        app.terminate()
        attachResults("C1-access")
    }

    // MARK: - Steps

    private func spanish(_ language: String = "es", _ region: String = "ES") -> [String] {
        ["-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_\(region)"]
    }

    @MainActor
    private func launch(language: String = "es", region: String = "ES",
                        arguments: [String] = [], freshLog: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = spanish(language, region) + (freshLog ? ["-DeviceTestFreshLog", "YES"] : []) + arguments
        app.launch()
        return app
    }

    /// Taps the first of these buttons that iOS shows (a permission alert).
    @MainActor
    private func tapSystemButton(_ labels: [String], timeout: TimeInterval) -> Bool {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for label in labels where springboard.buttons[label].exists {
                springboard.buttons[label].tap()
                return true
            }
            settle(0.3)
        }
        return false
    }

    @MainActor
    private func openSettings(in app: XCUIApplication, done: [String] = ["Listo"]) -> Bool {
        let gear = app.buttons["home.settings"]
        guard gear.waitForExistence(timeout: 30) else { return false }
        settle(1)
        gear.tap()
        return done.contains { app.buttons[$0].waitForExistence(timeout: 4) }
    }

    /// Settings → Ayuda → Reiniciar tutorial, and the tour back on Home.
    @MainActor
    private func restartTutorial(in app: XCUIApplication) -> Bool {
        guard openSettings(in: app), let row = scrollTo(app.buttons["Reiniciar tutorial"], in: app) else { return false }
        row.tap()
        let firstStop = app.staticTexts["Elige un día"]
        if firstStop.waitForExistence(timeout: 4) || app.buttons["Enséñame"].exists { return true }
        // If it only comes back at the next launch.
        app.terminate()
        app.launch()
        return firstStop.waitForExistence(timeout: 8) || app.buttons["Enséñame"].exists
    }

    @MainActor
    private func tapTourNext(_ app: XCUIApplication) {
        for label in ["Siguiente", "Entendido"] where app.buttons[label].exists {
            app.buttons[label].tap()
            return
        }
    }

    /// Tapping the date wheel opens the full calendar.
    @MainActor
    private func openCalendar(in app: XCUIApplication) -> Bool {
        let wheel = app.datePickers.firstMatch
        guard wheel.waitForExistence(timeout: 8) else { return false }
        wheel.tap()
        return app.staticTexts["LUN"].waitForExistence(timeout: 5) || app.staticTexts["DOM"].waitForExistence(timeout: 1)
    }

    /// The calendar's weekday header, left to right.
    @MainActor
    private func weekdayHeaders(in app: XCUIApplication) -> [String] {
        let names = ["LUN", "MAR", "MIÉ", "JUE", "VIE", "SÁB", "DOM"]
        return names
            .map { app.staticTexts[$0] }
            .filter(\.exists)
            .sorted { $0.frame.minX < $1.frame.minX }
            .map(\.label)
    }

    @MainActor
    private func openAlbumPicker(in app: XCUIApplication) -> Bool {
        let filter = app.buttons["home.albumFilter"]
        guard filter.waitForExistence(timeout: 30) else { return false }
        settle(1)
        filter.tap()
        return app.buttons.containing(NSPredicate(format: "label CONTAINS 'Favoritos'")).firstMatch.waitForExistence(timeout: 5)
    }

    @MainActor
    private func startSession(in app: XCUIApplication) -> Bool {
        let start = app.buttons["home.start"]
        guard start.waitForExistence(timeout: 30) else { return false }
        settle(1)
        start.tap()
        return app.staticTexts["swipe.counter"].waitForExistence(timeout: 20)
    }

    /// Double-tap skip, then wait for the counter to move on. A first-time
    /// hint can swallow the first double tap: then one tap clears it.
    @MainActor
    private func skip(_ app: XCUIApplication) {
        let counter = app.staticTexts["swipe.counter"]
        let before = counter.exists ? counter.label : ""
        let card = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        for attempt in 0..<2 {
            card.doubleTap()
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline {
                if counter.exists, counter.label != before { return }
                settle(0.2)
            }
            if attempt == 0 { card.tap(); settle(0.8) }
        }
    }

    @MainActor
    private func tapChip(_ label: String, in app: XCUIApplication) {
        guard let chip = scrollTo(app.buttons[label], in: app) else { return }
        chip.tap()
        settle(0.8)
    }

    /// Scrolls the screen until the element is on it and tappable.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) -> XCUIElement? {
        for _ in 0..<8 {
            if element.exists, element.isHittable { return element }
            app.swipeUp()
            settle(0.4)
        }
        return element.exists ? element : nil
    }

    // MARK: - Recording

    private enum Status: String { case pass, fail, review, skip }

    private struct Result: Codable {
        let id: String
        let title: String
        let status: String
        let note: String
    }

    @MainActor private var results: [Result] = []

    @MainActor
    private func record(_ id: String, _ title: String, _ status: Status, _ note: String = "") {
        results.append(Result(id: id, title: title, status: status.rawValue, note: note))
    }

    @MainActor
    private func check(_ id: String, _ title: String, _ passed: Bool, _ note: String = "") {
        record(id, title, passed ? .pass : .fail, note)
    }

    /// Apple's own accessibility audit. Findings go to the report for a
    /// look, never fail the run.
    @MainActor
    private func audit(_ id: String, _ title: String, in app: XCUIApplication,
                       types: XCUIAccessibilityAuditType = [.contrast, .textClipped]) {
        var findings: [String] = []
        do {
            try app.performAccessibilityAudit(for: types) { issue in
                let element = issue.element?.label ?? issue.element?.identifier ?? "?"
                findings.append("\(issue.compactDescription) (\(element.prefix(40)))")
                return true
            }
            record(id, title, findings.isEmpty ? .pass : .review,
                   findings.isEmpty ? "No findings" : findings.joined(separator: "; "))
        } catch {
            record(id, title, .review, "The audit couldn't run: \(error.localizedDescription)")
        }
    }

    @MainActor
    private func snap(_ id: String, _ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(id)__\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func attachResults(_ block: String) {
        do {
            let data = try JSONEncoder().encode(results)
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            attachment.name = "checks__\(block)"
            attachment.lifetime = .keepAlways
            add(attachment)
        } catch {
            XCTFail("DeviceChecks: couldn't encode the results of \(block): \(error)")
        }
        results.removeAll()
    }

    private func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    @MainActor
    private func settle(_ seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: seconds)
    }
}
