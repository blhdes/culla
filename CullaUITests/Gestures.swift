//
//  Gestures.swift
//  CullaUITests
//
//  The deck's gestures, finger by finger. Places are parts of the screen's
//  width and height: (0.5, 0.5) is its centre.
//

import XCTest

extension SandboxCase {
    /// The side the galleries come from (Settings → Galleries panel).
    enum PanelSide { case right, left }

    // MARK: - One finger

    func spot(_ place: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: place.x, dy: place.y))
    }

    /// Touches, moves and lets go. The touch is short because the deck takes
    /// 0.3 s as a long press. With a `hold` the finger stops before letting go,
    /// so only the distance counts and not the push.
    func drag(from start: CGPoint, to end: CGPoint, speed: CGFloat = 900, hold: TimeInterval = 0.1) throws {
        try stayInFront()
        spot(start).press(forDuration: 0.05, thenDragTo: spot(end), withVelocity: XCUIGestureVelocity(speed), thenHoldForDuration: hold)
    }

    /// The same with the distance in points, for the lines where a gesture starts to count.
    /// Slow: iOS adds the finger's push to the distance, and the robot's stop doesn't
    /// take it away. At 300 points a second, 40 counted as 83. At 80, as 51.
    func drag(from start: CGPoint, by points: CGVector, speed: CGFloat = 80, hold: TimeInterval = 0.5) throws {
        try stayInFront()
        let first = spot(start)
        first.press(forDuration: 0.05, thenDragTo: first.withOffset(points), withVelocity: XCUIGestureVelocity(speed), thenHoldForDuration: hold)
    }

    // MARK: - The deck

    /// Drops the card on a row of the galleries panel, counted from the top.
    func sortCard(into row: Int = 1, of rows: Int, side: PanelSide = .right, hold: TimeInterval = 0.1) throws {
        step = "dropping a photo on gallery \(row) of \(rows)"
        let height = (CGFloat(row) - 0.5) / CGFloat(rows)
        let start: CGFloat = side == .right ? 0.4 : 0.6, end: CGFloat = side == .right ? 0.8 : 0.2
        try drag(from: CGPoint(x: start, y: 0.5), to: CGPoint(x: end, y: height), hold: hold)
    }

    func dismissCard(side: PanelSide = .right, hold: TimeInterval = 0.1) throws {
        step = "dismissing a photo"
        let start: CGFloat = side == .right ? 0.75 : 0.25, end: CGFloat = side == .right ? 0.2 : 0.8
        try drag(from: CGPoint(x: start, y: 0.5), to: CGPoint(x: end, y: 0.5), hold: hold)
    }

    func favoriteCard(hold: TimeInterval = 0.1) throws {
        step = "swiping a photo up"
        try drag(from: CGPoint(x: 0.5, y: 0.62), to: CGPoint(x: 0.5, y: 0.36), hold: hold)
    }

    func shareCard(hold: TimeInterval = 0.1) throws {
        step = "swiping a photo down"
        try drag(from: CGPoint(x: 0.5, y: 0.36), to: CGPoint(x: 0.5, y: 0.62), hold: hold)
    }

    func skipCard() throws {
        step = "skipping a photo"
        try stayInFront()
        spot(CGPoint(x: 0.5, y: 0.45)).doubleTap()
    }

    /// «Deshacer» hides after two seconds. Tapping the date brings it back.
    func undo() throws {
        step = "undoing"
        for _ in 0..<5 {
            if let button = try stillUndoButton() { return try touch(button) }
            guard let date = dateButton(in: try screen()) else { break }
            try touch(date)
        }
        throw lost("«\(t("Undo"))» didn't show")
    }

    /// How many swipes there are to undo, after tapping the date. 0 if it isn't offered.
    func undoCount() throws -> Int {
        if try stillUndoButton() == nil, let date = dateButton(in: try screen()) { try touch(date) }
        guard let label = try stillUndoButton()?.label else { return 0 }
        return Int(label.filter(\.isNumber)) ?? 1
    }

    /// The button once it has stopped: it slides in where the date was, so a
    /// touch on its way misses it, or hits it when aiming at the date.
    private func stillUndoButton() throws -> Seen? {
        var last: Seen?
        for _ in 0..<8 {
            let button = undoButton(in: try screen())
            if let button, let last, abs(button.frame.midY - last.frame.midY) < 1 { return button }
            last = button
            rest(0.1)
        }
        return last
    }

    private func dateButton(in everything: [Seen]) -> Seen? {
        everything.first { $0.type == .button && $0.label.range(of: #"\d{4}"#, options: .regularExpression) != nil }
    }

    private func undoButton(in everything: [Seen]) -> Seen? {
        everything.first { $0.type == .button && $0.label.hasPrefix(t("Undo")) }
    }

    // MARK: - Reading it

    /// What the deck shows besides the photo.
    struct Deck {
        /// «3 / 280», with a «+» while it's still looking for clutter.
        var counter = ""
        /// The card's date, the only name a card has.
        var date = ""
        var hasHeart = false
        var chip: String?

        var numbers: [Int] { counter.split { !$0.isNumber }.compactMap { Int($0) } }
        /// The card's place, and how many there are.
        var place: Int { numbers.first ?? 0 }
        var total: Int { numbers.count > 1 ? numbers[1] : 0 }
        var isGrowing: Bool { counter.hasSuffix("+") }
    }

    func deck() throws -> Deck {
        let everything = try screen()
        var deck = Deck()
        deck.counter = everything.first { $0.identifier == "swipe.counter" }?.label ?? ""
        deck.chip = everything.first { $0.identifier == "swipe.chip" }?.label
        // Nothing else on this screen is a picture that ends in a year.
        deck.date = everything.first { $0.type == .image && $0.label.range(of: #"\d{4}$"#, options: .regularExpression) != nil }?.label ?? ""
        // The heart goes on the date's row. The big one of the gesture is over the photo.
        if let row = dateButton(in: everything)?.frame {
            deck.hasHeart = everything.contains { $0.identifier == "heart.fill" && abs($0.frame.midY - row.midY) < row.height }
        }
        return deck
    }

    /// The deck once `isReady`, or as it is when the time is up.
    @discardableResult
    func deck(within seconds: TimeInterval = 5, until isReady: (Deck) -> Bool) throws -> Deck {
        let deadline = Date().addingTimeInterval(seconds)
        var current = try deck()
        while !isReady(current), Date() < deadline {
            rest(0.1)
            current = try deck()
        }
        return current
    }

    /// Waits until one of the loose photos is the card that's up.
    @discardableResult
    func isUp(_ place: Int, within seconds: TimeInterval = 5) throws -> Bool {
        let date = words.date(Pretend.looseDate(place))
        return try deck(within: seconds) { $0.date == date }.date == date
    }
}
