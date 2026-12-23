import SwiftUI

/// Shown when the swipe stack has no photos left.
struct SwipeEmptyStateView: View {
    let dismissedCount: Int
    let isDeleting: Bool
    let onDelete: () -> Void
    let onBack: (() -> Void)?
    /// The clutter deck ran out of flagged photos, not of photos.
    var isClutterDeck = false
    /// Photos the clutter deck left out because they're only in iCloud.
    var notDownloadedCount = 0

    var body: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)

            Group {
                if isClutterDeck {
                    Text("No clutter left")
                } else {
                    Text("No more photos")
                }
            }
                .font(.title3)
                .fontWeight(.medium)

            Group {
                if isClutterDeck, notDownloadedCount > 0 {
                    Text("Not checked because they're only in iCloud: \(notDownloadedCount). Connect to Wi-Fi to check them.")
                } else if isClutterDeck {
                    Text("No other photos from this date on look like clutter.")
                } else {
                    Text("All photos from this date have been sorted or dismissed.")
                }
            }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Spacer()

            VStack(spacing: 12) {
                if dismissedCount > 0 {
                    Button(action: onDelete) {
                        Text("Delete \(dismissedCount)")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.large)
                    .disabled(isDeleting)
                    .padding(.horizontal, 40)
                }

                Button {
                    onBack?()
                } label: {
                    Text("Back to Calendar")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .padding(.horizontal, 40)
            }
            .padding(.bottom, 40)
        }
    }
}
