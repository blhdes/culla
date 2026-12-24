//
//  Screen.swift
//  CullaUITests
//
//  How the robot finds things on screen, by the words a person would read.
//

import UIKit
import XCTest

/// One thing on screen, as it was when the robot looked.
struct Seen {
    let type: XCUIElement.ElementType
    let label: String, identifier: String, value: String
    let frame: CGRect
    let isSelected: Bool, isEnabled: Bool
}

extension SandboxCase {
    /// The line for the robot has every album's name in it: never look in there.
    private static let stateIdentifier = "sandbox.state"

    // MARK: - Finding by words

    /// Something that says exactly `text`, or has it among other words (a
    /// button's icon can add its own name). Nil if it isn't there in time.
    func find(_ text: String, within seconds: TimeInterval = 8) -> XCUIElement? {
        let exactly = NSPredicate(format: "label == %@", text)
        let around = NSPredicate(format: "label CONTAINS %@ AND identifier != %@", text, Self.stateIdentifier)
        let anything = app.descendants(matching: .any)
        let queries = [app.buttons.matching(exactly), anything.matching(exactly), app.buttons.matching(around), anything.matching(around)]
        let deadline = Date().addingTimeInterval(seconds)
        repeat {
            for query in queries {
                if let found = front(query) { return found }
            }
            rest(0.1)
        } while Date() < deadline
        return nil
    }

    /// With several alike, the one that can be tapped: a sheet's own, not the one behind it.
    private func front(_ query: XCUIElementQuery) -> XCUIElement? {
        let all = query.allElementsBoundByIndex
        guard all.count > 1 else { return all.first }
        return all.first(where: \.isHittable) ?? all.last
    }

    func sees(_ text: String, within seconds: TimeInterval = 0) -> Bool { find(text, within: seconds) != nil }

    /// The title of a card: iOS writes them in capitals.
    func sees(title: String, within seconds: TimeInterval = 2) -> Bool {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", title)).firstMatch.waitForExistence(timeout: seconds)
    }

    /// The number at the right of a text, on the same line.
    func value(beside name: String) throws -> String? {
        var texts = try screen().filter { $0.type == .staticText && $0.frame.height > 0 }.map { (label: $0.label, frame: $0.frame) }
        // The summary's card is modal for VoiceOver, and the picture of the whole
        // screen leaves its texts out. Asked for one by one, they're there.
        if !texts.contains(where: { $0.label == name }) {
            texts = app.staticTexts.allElementsBoundByIndex.map { (label: $0.label, frame: $0.frame) }
        }
        // The same words can also be somewhere else, like a chart's legend.
        for row in texts.reversed() where row.label == name {
            let value = texts.first {
                abs($0.frame.midY - row.frame.midY) < 6 && $0.frame.minX > row.frame.maxX && $0.label.contains(where: \.isNumber)
            }
            if let value { return value.label }
        }
        return nil
    }

    /// Waits for something to go away. False if it's still there when the time is up.
    func isGone(_ text: String, within seconds: TimeInterval = 5) -> Bool {
        time(upTo: seconds) { !sees(text) } != nil
    }

    func tap(_ text: String, within seconds: TimeInterval = 8) throws {
        step = "tapping «\(text)»"
        try stayInFront()
        guard let found = find(text, within: seconds) else { throw lost("There's no «\(text)» to tap") }
        found.tap()
    }

    func tap(_ element: XCUIElement, _ what: String, within seconds: TimeInterval = 8) throws {
        try need(element, what, within: seconds)
        step = "tapping \(what)"
        try stayInFront()
        element.tap()
    }

    /// Taps something that may be further down a list.
    func tapInList(_ text: String) throws {
        step = "looking for «\(text)» in the list"
        // Only rows that can be tapped: Home, behind the list, can have the same words.
        let rows = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", text, text + ","))
        func row() -> XCUIElement? { rows.allElementsBoundByIndex.first(where: \.isHittable) ?? find(text, within: 0.4) }
        for _ in 0..<14 {
            // Not at the very bottom: the search field floats over the last rows.
            if let found = row(), found.isHittable, found.frame.midY < screenSize.height * 0.86 { return found.tap() }
            try drag(from: CGPoint(x: 0.5, y: 0.75), to: CGPoint(x: 0.5, y: 0.45), hold: 0.2)
        }
        // The end of the list, with nowhere further to scroll.
        if let found = row(), found.isHittable { return found.tap() }
        throw lost("«\(text)» isn't in the list")
    }

    /// Scrolls down until it's there and can be tapped.
    @discardableResult
    func reveal(_ element: XCUIElement, _ what: String) throws -> XCUIElement {
        step = "scrolling to \(what)"
        for _ in 0..<10 {
            if element.exists, element.isHittable { return element }
            try drag(from: CGPoint(x: 0.5, y: 0.72), to: CGPoint(x: 0.5, y: 0.42), hold: 0.2)
        }
        throw lost("\(what) isn't anywhere on this screen")
    }

    // MARK: - Reading all of it

    /// Everything on screen, read in one go: asking for things one by one takes seconds.
    func screen() throws -> [Seen] {
        var all: [Seen] = []
        func look(at element: any XCUIElementSnapshot) {
            if element.identifier != Self.stateIdentifier {
                all.append(Seen(
                    type: element.elementType, label: element.label, identifier: element.identifier,
                    value: element.value as? String ?? "", frame: element.frame,
                    isSelected: element.isSelected, isEnabled: element.isEnabled
                ))
            }
            element.children.forEach(look)
        }
        look(at: try app.snapshot())
        return all
    }

    /// Taps where something was. Quicker than `tap`, for what goes away by itself.
    func touch(_ seen: Seen) throws {
        try stayInFront()
        let corner = app.coordinate(withNormalizedOffset: .zero)
        corner.withOffset(CGVector(dx: seen.frame.midX, dy: seen.frame.midY)).tap()
    }

    var screenSize: CGSize { app.frame.size }

    // MARK: - Colours

    /// A picture of the whole screen, to look at its colours.
    func picture() -> Picture { Picture(XCUIScreen.main.screenshot().image) }

    struct Picture {
        private let whole: CGImage?
        private let scale: CGFloat

        init(_ image: UIImage) {
            whole = image.cgImage
            scale = image.scale
        }

        /// The colour of one point: red, green and blue, from 0 to 255. Empty if it's off the screen.
        func color(at point: CGPoint) -> [Int] {
            guard let dot = whole?.cropping(to: CGRect(x: Int(point.x * scale), y: Int(point.y * scale), width: 1, height: 1)) else { return [] }
            var bytes = [UInt8](repeating: 0, count: 4)
            let context = CGContext(
                data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.draw(dot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return bytes.prefix(3).map(Int.init)
        }
    }

    /// How far apart two colours are: 0 is the same, and past 60 anyone sees it.
    func difference(_ one: [Int], _ other: [Int]) -> Int {
        guard one.count == 3, other.count == 3 else { return 0 }
        return Int(zip(one, other).map { Double(($0 - $1) * ($0 - $1)) }.reduce(0, +).squareRoot())
    }

    // MARK: - Grey tiles

    /// Where the photos of a three-column grid are, the ones that are whole on screen.
    func gridTiles() throws -> [CGRect] {
        let size = screenSize
        return try screen().filter {
            $0.type == .button && $0.label.range(of: #"\d{4}"#, options: .regularExpression) != nil
                && abs($0.frame.width - size.width / 3) < 4 && $0.frame.minY > 0 && $0.frame.maxY < size.height
        }.map(\.frame)
    }

    /// How many of these have the same colour all over: a photo that isn't
    /// there any more is a plain grey square. Pretend photos never are.
    func greyTiles(among tiles: [CGRect]) -> Int {
        let picture = picture()
        return tiles.count { tile in
            let corners = [(0.2, 0.25), (0.75, 0.25), (0.25, 0.75), (0.8, 0.7)].map { x, y in
                picture.color(at: CGPoint(x: tile.minX + tile.width * x, y: tile.minY + tile.height * y))
            }
            return corners.allSatisfy { difference($0, corners[0]) < 6 }
        }
    }

    // MARK: - Typing

    /// Writes in the field that has the keyboard, over what it says now.
    func type(_ text: String, in field: XCUIElement, _ what: String) throws {
        try tap(field, what)
        let old = (field.value as? String) ?? ""
        if !old.isEmpty, old != field.placeholderValue {
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        // To the app, not to the field: some are found by what they say, and that has just changed.
        app.typeText(text)
    }
}
