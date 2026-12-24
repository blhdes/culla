#if CULLA_SANDBOX
import Photos   // Only for PHAuthorizationStatus.
import UIKit

/// The test app's own windows, on top of Culla's: the messages iOS would show
/// before giving access or deleting, and one line that only the robot reads.
@MainActor
enum SandboxScreen {
    private static var scene: UIWindowScene?
    private static var line: UIWindow?
    private static var question: UIWindow?
    private static var report: SandboxLibrary.Report?
    /// Waiting for the first window: asked before there was one.
    private static var waiting: [() -> Void] = []

    static func start() {
        NotificationCenter.default.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: .main) { note in
            let scene = note.object as? UIWindowScene
            MainActor.assumeIsolated { attach(to: scene) }
        }
    }

    private static func attach(to scene: UIWindowScene?) {
        guard let scene, self.scene == nil else { return }
        self.scene = scene
        // One point in the corner, so it covers nothing and takes no taps.
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        window.windowLevel = .alert + 1
        window.rootViewController = UIViewController()
        window.rootViewController?.view.backgroundColor = .clear
        window.rootViewController?.view.isAccessibilityElement = true
        window.rootViewController?.view.accessibilityTraits = .staticText
        window.rootViewController?.view.accessibilityIdentifier = "sandbox.state"
        window.isHidden = false
        line = window
        write()
        waiting.forEach { $0() }
        waiting = []
    }

    // MARK: - The line the robot reads

    /// The library as it is now, and what Culla has said and done with the vibrator.
    private struct Line: Encodable {
        var library: SandboxLibrary.Report
        var senses: SandboxSenses.Notes
    }

    static func show(_ report: SandboxLibrary.Report) {
        self.report = report
        write()
    }

    static func write() {
        guard let line, let report else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let text = try encoder.encode(Line(library: report, senses: SandboxSenses.notes))
            line.rootViewController?.view.accessibilityLabel = String(decoding: text, as: UTF8.self)
        } catch {
            print("[sandbox] couldn't write the line for the robot: \(error)")
        }
    }

    // MARK: - iOS's messages

    static func askToDelete(_ count: Int) async -> Bool {
        await ask("¿Permitir que «Culla pruebas» elimine \(count) \(count == 1 ? "foto" : "fotos")?", [
            ("No permitir", "sandbox.delete.deny", .cancel, false),
            ("Eliminar", "sandbox.delete.allow", .destructive, true),
        ])
    }

    static func askForAccess() async -> PHAuthorizationStatus {
        await ask("«Culla pruebas» quiere acceder a tus fotos", [
            ("Limitar el acceso…", "sandbox.access.limited", .default, .limited),
            ("Permitir acceso completo", "sandbox.access.full", .default, .authorized),
            ("No permitir", "sandbox.access.none", .cancel, .denied),
        ])
    }

    private static func ask<Answer: Sendable>(_ title: String, _ options: [(String, String, UIAlertAction.Style, Answer)]) async -> Answer {
        await withCheckedContinuation { continuation in
            let alert = UIAlertController(title: title, message: "Fotos inventadas. Las tuyas no se tocan.", preferredStyle: .alert)
            for (label, identifier, style, answer) in options {
                let action = UIAlertAction(title: label, style: style) { _ in
                    question?.isHidden = true
                    question = nil
                    continuation.resume(returning: answer)
                }
                action.accessibilityIdentifier = identifier
                alert.addAction(action)
            }
            whenReady { scene in
                let window = UIWindow(windowScene: scene)
                window.windowLevel = .alert + 2
                window.rootViewController = UIViewController()
                window.isHidden = false
                question = window
                window.rootViewController?.present(alert, animated: true)
            }
        }
    }

    private static func whenReady(_ body: @escaping (UIWindowScene) -> Void) {
        if let scene { return body(scene) }
        waiting.append { if let scene { body(scene) } }
    }
}
#endif
