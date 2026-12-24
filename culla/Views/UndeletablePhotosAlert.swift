import SwiftUI

/// The photos iOS wouldn't delete the last time, for the alert below.
struct DeleteRefusal {
    var isShown = false
    /// The ones no app can delete: the alert offers to take them out of the trash.
    private(set) var protected: Set<String> = []

    init() {}

    init(_ result: PhotoLibraryService.DeletionResult) {
        isShown = !result.refused.isEmpty
        protected = result.protected
    }
}

extension View {
    /// Tells the user that iOS wouldn't delete some photos. Without it they'd
    /// just stay where they were, and look like a delete that failed.
    func undeletablePhotosAlert(isPresented: Binding<Bool>) -> some View {
        alert("Some photos couldn't be deleted", isPresented: isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("They're still in your library. iOS doesn't let Culla delete photos that are in a shared album or synced from a computer.")
        }
    }

    /// The same, where the photos came from the trash: they'd stay there forever,
    /// so it also offers to recover them.
    func undeletablePhotosAlert(
        _ refusal: Binding<DeleteRefusal>, onRecover: @escaping (Set<String>) -> Void
    ) -> some View {
        alert("Some photos couldn't be deleted", isPresented: refusal.isShown) {
            let photos = refusal.wrappedValue.protected
            if photos.isEmpty {
                Button("OK", role: .cancel) {}
            } else {
                Button("Recover") { onRecover(photos) }
                Button("Not Now", role: .cancel) {}
            }
        } message: {
            if refusal.wrappedValue.protected.isEmpty {
                Text("They're still in your library. iOS doesn't let Culla delete photos that are in a shared album or synced from a computer.")
            } else {
                Text("iOS doesn't let Culla delete photos that are in a shared album or synced from a computer. Recover them from Dismissed Photos?")
            }
        }
    }
}
