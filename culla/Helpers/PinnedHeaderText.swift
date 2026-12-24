import SwiftUI

/// The text of a list header that stays pinned while the rows pass under it.
/// Pinned, it goes on a glass capsule like the `SortChip` beside it, or it would
/// get mixed up with the row below. At rest it's plain text.
struct PinnedHeaderText: View {
    let text: String
    let color: Color
    /// Where the list starts, right under the navigation bar, on the screen.
    let listTop: CGFloat

    @State private var isPinned = false

    var body: some View {
        Text(text)
            .font(.system(.footnote, design: .rounded).weight(.medium))
            .foregroundStyle(isPinned ? Color.primary : color)
            .padding(.horizontal, isPinned ? 12 : 0)
            .background {
                if isPinned {
                    // Bigger than the text without making the header taller.
                    Color.clear
                        .glassSurface(in: Capsule())
                        .padding(.vertical, -7)
                        .transition(.opacity)
                }
            }
            .onGeometryChange(for: Bool.self) { [listTop] proxy in
                proxy.frame(in: .global).minY < listTop + 20
            } action: { isNowPinned in
                withAnimation(.snappy) { isPinned = isNowPinned }
            }
    }
}
