//
//  S12_Deleting.swift
//  CullaUITests
//
//  Section 12 of the list: photos iOS won't let an app delete, like the ones
//  in a shared album, among others that it will.
//

import XCTest

final class S12_Deleting: SandboxCase {
    func test1_somethingThatCannotBeDeleted() throws {
        covers("C12.15", "C12.16", "C12.25")
        // Four photos that day: the second and the fourth can't be deleted.
        try open(day: Pretend.sharedDay)
        try startDeck()
        for place in 2...5 {
            try dismissCard()
            try deck { $0.place == place }
        }
        try leaveDeck()
        try openTrash()
        let warning = t("Some photos couldn't be deleted")

        try tap(t("Delete All"))
        try answerDelete(false)
        rest(2)
        let none = try now().library.deleted
        check("C12.16", "«No permitir»: nothing is deleted, and «\(warning)» doesn't show", none.isEmpty && !sees(warning) && sees(t("%lld photos", 4)))

        try tap(t("Delete All"))
        try answerDelete(true)
        let isTold = sees(warning, within: 8)
        rest(0.5)
        snap("C12.15", "warning")
        let gone = try now().library.deleted
        check("C12.15", "The two normal ones are deleted, and «\(warning)» explains the rest", isTold && gone == ["prestada-01", "prestada-03"], gone.joined(separator: ", "))
        guard isTold else { return }
        try tap(app.alerts.firstMatch.buttons[t("Not Now")], "«\(t("Not Now"))»")
        check("C12.15", "… and the other two are still in the trash", sees(t("%lld photos", 2), within: 4))

        rest(3) // The message about the deleted ones goes away by itself.
        try tap(t("Delete All"))
        guard sees(warning, within: 8) else { throw lost("Only the two that can't be deleted: the warning didn't show") }
        try tap(app.alerts.firstMatch.buttons[t("Recover")], "«\(t("Recover"))»")
        let isEmpty = sees(t("No Dismissed Photos"), within: 4)
        let kept = try now().library.deleted
        check("C12.25", "«\(t("Recover"))» takes them out of the trash, and they stay in the library", isEmpty && kept == gone, kept.joined(separator: ", "))
    }
}
