#if CULLA_SANDBOX
import Accessibility
import UIKit

// What Culla says with VoiceOver and when it makes the iPhone vibrate. It all
// still happens; the test app also writes it down, because the robot can't
// hear or feel, and a message is only on screen for a second.

/// The last messages and vibrations, for the line the robot reads.
@MainActor
enum SandboxSenses {
    struct Notes: Encodable {
        /// The latest ones, oldest first, and how many there have been in all.
        var said: [String] = [], saidCount = 0
        var felt: [String] = [], feltCount = 0
    }

    private(set) static var notes = Notes()

    static func said(_ message: String) {
        notes.said = (notes.said + [message]).suffix(12)
        notes.saidCount += 1
        SandboxScreen.write()
    }

    static func felt(_ vibration: String) {
        notes.felt = (notes.felt + [vibration]).suffix(24)
        notes.feltCount += 1
        SandboxScreen.write()
    }
}

// MARK: - VoiceOver

@MainActor
enum AccessibilityNotification {
    @MainActor
    struct Announcement {
        private let text: AttributedString
        init(_ text: AttributedString) { self.text = text }

        func post() {
            Accessibility.AccessibilityNotification.Announcement(text).post()
            SandboxSenses.said(String(text.characters))
        }
    }
}

// MARK: - Vibrations

@MainActor
final class UIImpactFeedbackGenerator {
    typealias FeedbackStyle = UIKit.UIImpactFeedbackGenerator.FeedbackStyle
    private let real: UIKit.UIImpactFeedbackGenerator
    private let name: String

    init(style: FeedbackStyle) {
        real = UIKit.UIImpactFeedbackGenerator(style: style)
        switch style {
        case .light: name = "light"
        case .medium: name = "medium"
        case .rigid: name = "rigid"
        default: name = "other"
        }
    }

    func impactOccurred() {
        real.impactOccurred()
        SandboxSenses.felt(name)
    }
}

@MainActor
final class UISelectionFeedbackGenerator {
    func selectionChanged() {
        UIKit.UISelectionFeedbackGenerator().selectionChanged()
        SandboxSenses.felt("tick")
    }
}

@MainActor
final class UINotificationFeedbackGenerator {
    typealias FeedbackType = UIKit.UINotificationFeedbackGenerator.FeedbackType

    func notificationOccurred(_ type: FeedbackType) {
        UIKit.UINotificationFeedbackGenerator().notificationOccurred(type)
        SandboxSenses.felt(type == .success ? "success" : type == .warning ? "warning" : "error")
    }
}
#endif
