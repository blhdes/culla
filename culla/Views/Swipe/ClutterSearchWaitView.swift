import SwiftUI

/// The clutter deck when no card is ready yet: it just opened, or the user
/// swiped faster than Vision checks. The next card replaces this as soon as
/// the search finds one, in the place its photo will take.
struct ClutterSearchWaitView: View {
    let checkedCount: Int

    var body: some View {
        ZStack {
            PhotoSkeleton()
                .skeleton()
                // The words below already say what's going on.
                .accessibilityHidden(true)
                .ignoresSafeArea()
            VStack(spacing: 6) {
                Text("Looking for clutter…")
                    .font(.headline)
                Text("\(checkedCount) photos checked")
                    .font(.subheadline)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: checkedCount)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
