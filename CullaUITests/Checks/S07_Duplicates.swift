//
//  S07_Duplicates.swift
//  CullaUITests
//
//  Section 7 of the list: looking for duplicates. The burst has five shots of
//  one place, two seconds apart, and there are four other photos in that hour.
//

import XCTest

final class S07_Duplicates: SandboxCase {
    private let first = Pretend.photo("rafaga", 1)

    /// The two photos being compared, as VoiceOver reads them: «Original, 10:00:00».
    private struct Pair: Equatable {
        let original: String, duplicate: String
    }

    private func pair() throws -> Pair {
        let buttons = try screen().filter { $0.type == .button }.map(\.label)
        func label(_ name: String) -> String { buttons.first { $0.hasPrefix(t(name) + ",") } ?? "" }
        return Pair(original: label("Original"), duplicate: label("Duplicate"))
    }

    private func photo(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t(name) + ",")).firstMatch
    }

    private func keep(_ name: String) throws { try tap(photo(name), "the photo «\(t(name))»") }

    /// «2 de 4 duplicados».
    private func isAt(_ place: Int) -> Bool { sees(t("%lld of %lld duplicates", place, 4), within: 4) }

    private func ending(marked: Int) -> String { t("%lld duplicates found — %lld marked for deletion", 4, marked) }

    // MARK: - From the first pair to the last

    func test1_aWholeSweep() throws {
        covers("C7.1", "C7.2", "C10.V.1")
        try open()
        try startSweep(from: first)
        rest(0.5)
        snap("C10.V.1", "first-pair")
        let start = try now()
        var counters = [isAt(1)]
        let one = try pair()
        try keep("Original")
        counters.append(isAt(2))
        let two = try pair()
        // Keeping the copy makes it the original of the next pair.
        try keep("Duplicate")
        counters.append(isAt(3))
        let three = try pair()
        check("C7.1", "Keeping the copy makes it the new original", three.original.suffix(8) == two.duplicate.suffix(8), "«\(two.duplicate)» → «\(three.original)»")

        try tap(t("Undo"))
        let isBack = isAt(2)
        let again = try pair()
        check("C7.2", "Undo puts the last pair back, as it was", isBack && again == two, "«\(again.original)» and «\(again.duplicate)»")

        for place in 3...4 {
            try keep("Original")
            counters.append(isAt(place))
        }
        let four = try pair()
        try keep("Original")
        let isOver = sees(t("Sweep complete"), within: 5) && sees(ending(marked: 4))
        snap("C7.1", "the-end")
        check("C7.1", "The counters are right from «1 de 4» to the end", !counters.contains(false) && isOver, "«\(ending(marked: 4))»")
        let felt = try now().senses.felt(since: start.senses).filter { $0 == "medium" }
        check("C7.1", "… and each photo kept vibrates", felt.count == 5, "\(felt.count) vibrations for 5 photos kept")

        let offered = Set([one, two, three, four].map { String($0.duplicate.suffix(2)) })
        check("C10.V.1", "It offers the near-identical shots of the burst, and none of the other four photos of that hour",
              offered == ["02", "04", "06", "08"], "Seconds of the photos offered: \(offered.sorted().joined(separator: ", "))")
    }

    // MARK: - Too fast

    func test2_tooFast() throws {
        covers("C7.3")
        try open()
        try startSweep(from: first)
        // The quickest a finger can be: the second tap comes while the first photo is still going.
        try stayInFront()
        try need(photo("Original"), "the first pair").doubleTap()
        rest(1.2)
        check("C7.3", "Two quick taps on the photo to keep decide one pair, not two", isAt(2))

        try keep("Original")
        app.buttons[t("Skip")].tap()
        rest(1.2)
        // «Saltar» in time does nothing: the third pair is up. Late, it skips that one.
        let isInTime = isAt(3)
        for _ in 0..<3 where app.buttons[t("Skip")].exists {
            app.buttons[t("Skip")].tap()
            rest(0.4)
        }
        let isRight = sees(ending(marked: 2), within: 4)
        let title = "Keep and, right away, «Saltar»: the next pair isn't decided by itself"
        if isRight, !isInTime {
            note("C7.3", title, .review, "Nothing was decided by itself, but the robot's «Saltar» came late. Try it once by hand")
        } else {
            check("C7.3", title, isRight)
        }
    }

    // MARK: - Deleting

    func test3_deletingTheMarked() throws {
        covers("C7.4", "C7.5", "C12.14")
        // Two photos were in the trash already, from a session before.
        try open(trash: "\(Pretend.loose(1)) \(Pretend.loose(2))")
        try startSweep(from: first)
        for place in 2...3 {
            try keep("Original")
            _ = isAt(place)
        }
        for _ in 0..<2 {
            try tap(t("Skip"))
            rest(0.4)
        }
        let button = app.buttons[t("Delete %lld", 2)]
        try tap(button, "«\(t("Delete %lld", 2))»")
        try answerDelete(false)
        rest(1.5)
        let before = try now().library
        check("C7.5", "«No permitir» deletes nothing and keeps the two marked", before.deleted.isEmpty && button.exists && sees(ending(marked: 2)))

        // Twice, quicker than iOS puts its question up.
        try stayInFront()
        button.doubleTap()
        try need(app.alerts.firstMatch, "iOS's question before deleting")
        rest(1.5)
        let asked = try now().library.questions - before.questions
        try answerDelete(true)
        rest(1.5)
        let after = try now(until: { $0.library.deleted.count == 2 }).library
        check("C12.14", "Two quick taps on «Eliminar 2»: iOS asks once",
              asked == 1 && after.questions == before.questions + 1 && !app.alerts.firstMatch.exists, "It asked \(after.questions - before.questions) times")
        check("C7.4", "It deletes only the two marked here", after.deleted.count == 2 && after.deleted.allSatisfy { $0.hasPrefix("rafaga") }, after.deleted.joined(separator: ", "))
        try tap(t("Done"))
        try openTrash()
        check("C7.4", "… and the two from before are still in the trash", sees(t("%lld photos", 2), within: 3))
    }

    // MARK: - While it looks

    func test4_whileItLooks() throws {
        covers("C10.V.6")
        try open()
        try choose(mode: t("Duplicates"))
        try tap(app.buttons[t("Sweep")], "the button for looking for duplicates")
        // This one has sixty photos around it, so there's time to see it.
        let start = Date()
        try pickForSweep("feria-30")
        clip("C10.V.6", "looking", since: start)
        note("C10.V.6", "«Buscando duplicados…» moves smoothly while it looks", .review, "Watch the piece of video: the photo you picked is there, the empty place beside it breathes without stopping, and nothing jumps when the pair comes")

        // The burst twice without leaving: the log says how much of it was already looked at.
        for place in 1...2 {
            for _ in 0..<50 where app.buttons[t("Skip")].exists {
                app.buttons[t("Skip")].tap()
                rest(0.3)
            }
            try tap(t("Pick Another Photo"))
            try pickForSweep(Pretend.photo("rafaga", place))
        }
    }
}
