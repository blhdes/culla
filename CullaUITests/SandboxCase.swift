//
//  SandboxCase.swift
//  CullaUITests
//
//  What every check of the robot shares. The checks answer the boxes of the
//  test list in the vault (Projects/Culla/Phases/fresh-install-test-pass.md):
//  `C4.12` is section 4, twelfth box; `C10.Q5.2` is section 10, Part Q5,
//  second box. scripts/device-test/device-test.sh runs them on the iPhone
//  (never the simulator) and turns the results into one report.
//
//  The robot only opens «Culla pruebas» (agu.culla.pruebas): Culla with a
//  pretend photo library (culla/Sandbox) that can't reach the iPhone's photos.
//  It never opens the real Culla, and never changes a setting of the iPhone.
//

import XCTest

@MainActor
class SandboxCase: XCTestCase {
    static let bundleIdentifier = "agu.culla.pruebas"

    lazy var app = XCUIApplication(bundleIdentifier: SandboxCase.bundleIdentifier)
    private(set) var words = Words(language: "es")

    /// The robot can't go on: something it needs isn't there.
    struct Lost: Error, CustomStringConvertible { let description: String }

    // MARK: - Opening the test app

    enum Library: String { case normal, big, empty, store }

    /// Opens the test app with everything as the check wants to find it (see
    /// `culla/Sandbox/SandboxStart.swift`). With `library` nil it opens as the
    /// last time left it. The tour and the deck's first-time hints are off, unless
    /// it opens `asNewUser`, or `withHints` for the hints alone.
    func open(
        _ library: Library? = .normal, access: String? = nil, galleries: [String] = [], trash: String? = nil,
        day: String? = nil, closed: String? = nil, away: String? = nil, isSlow: Bool = false,
        hasHistory: Bool = false, hold: String? = nil, asNewUser: Bool = false, withHints: Bool = false, language: String = "es", settings: [String: String] = [:]
    ) throws {
        step = "opening the test app"
        words = Words(language: language)
        var orders = ["SANDBOX_TEST": name]
        orders["SANDBOX_START_OVER"] = library?.rawValue
        orders["SANDBOX_ACCESS"] = access
        orders["SANDBOX_GALLERIES"] = galleries.isEmpty ? nil : galleries.joined(separator: ",")
        orders["SANDBOX_TRASH"] = trash
        orders["SANDBOX_HISTORY"] = hasHistory ? "1" : nil
        orders["SANDBOX_DAY"] = day
        orders["SANDBOX_HOLD"] = hold
        orders["SANDBOX_CLOSED"] = closed
        orders["SANDBOX_AWAY"] = away
        orders["SANDBOX_SLOW"] = isSlow ? "1" : nil
        app.launchEnvironment = orders

        var arguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", words.locale.identifier]
        let hints = ["hasSeenSwipeHint", "hasSeenSkipTooltip", "hasSeenZoomTooltip"]
        let done = asNewUser ? [] : ["hasCompletedWalkthrough"] + (withHints ? [] : hints)
        for key in done { arguments += ["-\(key)", "YES"] }
        for (key, value) in settings { arguments += ["-\(key)", value] }
        app.launchArguments = arguments
        app.launch()

        guard app.wait(for: .runningForeground, timeout: 30) else { throw lost("«Culla pruebas» didn't open") }
        try need(stateLine, "the pretend library's line", within: 15)
    }

    /// Everything the robot does goes to whatever is in front, so it stops if
    /// that isn't the test app (a call, a message he opened…).
    func stayInFront() throws {
        guard app.state == .runningForeground else { throw lost("«Culla pruebas» isn't in front any more") }
    }

    // MARK: - What the pretend library says

    private var stateLine: XCUIElement { app.descendants(matching: .any)["sandbox.state"] }

    /// The pretend library, and what Culla has said and vibrated, right now.
    func now() throws -> PretendState {
        guard stateLine.exists else { throw lost("the pretend library's line isn't on screen") }
        do {
            return try JSONDecoder().decode(PretendState.self, from: Data(stateLine.label.utf8))
        } catch {
            throw lost("the pretend library's line can't be read: \(error)")
        }
    }

    /// The same, once `isReady`, or as it is when the time is up.
    @discardableResult
    func now(within seconds: TimeInterval = 6, until isReady: (PretendState) -> Bool) throws -> PretendState {
        let deadline = Date().addingTimeInterval(seconds)
        var state = try now()
        while !isReady(state), Date() < deadline {
            rest(0.2)
            state = try now()
        }
        return state
    }

    // MARK: - Waiting

    /// Where the robot is, for the report if it stops.
    var step = "starting"

    func lost(_ why: String) -> Lost {
        snap("lost", why)
        return Lost(description: why)
    }

    /// Waits for something the check can't go on without.
    @discardableResult
    func need(_ element: XCUIElement, _ what: String, within seconds: TimeInterval = 8) throws -> XCUIElement {
        step = "waiting for \(what)"
        guard element.waitForExistence(timeout: seconds) else { throw lost("\(what) never showed") }
        return element
    }

    /// Seconds until `isReady`, or nil if it isn't in time.
    func time(upTo limit: TimeInterval = 10, until isReady: () throws -> Bool) rethrows -> TimeInterval? {
        let start = Date()
        repeat {
            if try isReady() { return Date().timeIntervalSince(start) }
            rest(0.05)
        } while Date().timeIntervalSince(start) < limit
        return nil
    }

    func rest(_ seconds: TimeInterval) { RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds)) }

    // MARK: - Writing it down

    enum Status: String, Codable { case pass, fail, review, skip, lost }

    private struct Result: Codable {
        let id: String, title: String, status: Status, note: String
    }

    /// Halfway through a gesture there's no way to take a picture, so the
    /// report cuts some out of the screen recording at this time. Or the whole
    /// piece, for what has to be seen moving.
    private struct Moment: Codable {
        let id: String, name: String, from: Date, to: Date, isClip: Bool
    }

    private var promised: [String] = []
    private var results: [Result] = []
    private var moments: [Moment] = []
    private var trouble: String?

    /// The boxes this check answers. If the robot stops before one of them,
    /// the report says so instead of leaving it out.
    func covers(_ ids: String...) { promised += ids }

    func note(_ id: String, _ title: String, _ status: Status, _ note: String = "") {
        results.append(Result(id: id, title: title, status: status, note: note))
    }

    func check(_ id: String, _ title: String, _ passed: Bool, _ note: String = "") {
        self.note(id, title, passed ? .pass : .fail, note)
        if !passed { snap(id, "failed") }
    }

    /// For times: XCTest's own waits are in them, so a slow one is for a look, not a failure.
    func check(_ id: String, _ title: String, seconds: TimeInterval?, under limit: TimeInterval) {
        guard let seconds else { return check(id, title, false, "It never happened") }
        note(id, title, seconds < limit ? .pass : .review,
             String(format: "%.1f s (expected under %.1f; the robot's own waits count too)", seconds, limit))
    }

    func snap(_ id: String, _ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "\(id)__\(name)"
        picture.lifetime = .keepAlways
        add(picture)
    }

    func moment(_ id: String, _ name: String, heldFor seconds: TimeInterval) {
        let end = Date()
        moments.append(Moment(id: id, name: name, from: end.addingTimeInterval(-seconds), to: end, isClip: false))
    }

    func clip(_ id: String, _ name: String, since start: Date) {
        moments.append(Moment(id: id, name: name, from: start, to: Date(), isClip: true))
    }

    /// Apple's own accessibility check. What it finds goes to the report for a look.
    func audit(_ id: String, _ title: String, _ types: XCUIAccessibilityAuditType) {
        var findings: [String] = []
        do {
            try app.performAccessibilityAudit(for: types) { issue in
                let element = issue.element?.label ?? issue.element?.identifier ?? "?"
                findings.append("\(issue.compactDescription) (\(element.prefix(40)))")
                return true
            }
            note(id, title, findings.isEmpty ? .pass : .review, findings.isEmpty ? "No findings" : findings.joined(separator: "; "))
        } catch {
            note(id, title, .review, "The audit couldn't run: \(error.localizedDescription)")
        }
    }

    // MARK: - Before and after each check

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        for id in promised where !results.contains(where: { $0.id == id }) {
            note(id, "The robot didn't get here", .lost, "It stopped at: \(step)\(trouble.map { ". \($0)" } ?? "")")
        }
        attach(results, as: "checks")
        if !moments.isEmpty { attach(moments, as: "moments") }
        app.terminate()
    }

    nonisolated override func record(_ issue: XCTIssue) {
        let words = issue.compactDescription
        if Thread.isMainThread { MainActor.assumeIsolated { trouble = words } }
        super.record(issue)
    }

    private func attach(_ things: some Encodable, as kind: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        do {
            let file = XCTAttachment(data: try encoder.encode(things), uniformTypeIdentifier: "public.json")
            file.name = "\(kind)__\(name)"
            file.lifetime = .keepAlways
            add(file)
        } catch {
            XCTFail("Couldn't write the \(kind) of \(name) down: \(error)")
        }
    }
}
