import SwiftUI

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
}
