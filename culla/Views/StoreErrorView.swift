import SwiftUI

/// Shown instead of the app when its data can't be opened, which used to close
/// Culla at every launch.
struct StoreErrorView: View {
    let onRetry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Culla can't open its data", systemImage: "exclamationmark.triangle")
        } description: {
            Text("Your photos are safe in the Photos app. Close Culla and open it again. If this keeps happening, look for an update in the App Store.")
        } actions: {
            Button("Try again", action: onRetry)
                .buttonStyle(.bordered)
        }
    }
}
