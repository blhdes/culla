import UIKit

/// Asks iOS for a little more time (about 30 seconds) to finish work that's
/// already under way when the user leaves the app.
final class ExtraBackgroundTime {
    private let name: String
    private var task = UIBackgroundTaskIdentifier.invalid

    init(_ name: String) {
        self.name = name
    }

    func begin() {
        guard task == .invalid else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            print("culla: No background time left for \"\(self?.name ?? "")\"")
            self?.end()
        }
    }

    /// Must follow every `begin()`, or iOS closes the app.
    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
