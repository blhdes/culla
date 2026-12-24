import SwiftUI

/// The round box of a gallery in a list. When it's on, it's the only thing in
/// the row with the gallery's colour, so ten galleries don't make a rainbow
/// (chosen in the workshop, 2026-12-24: `row: .glass, check: .fill`).
struct GalleryCheck: View {
    let isOn: Bool
    let color: Color

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Circle()
            .fill(isOn ? color : .clear)
            .strokeBorder(isOn ? AnyShapeStyle(.clear) : AnyShapeStyle(.tertiary), lineWidth: 1.5)
            .frame(width: 24, height: 24)
            .overlay {
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        // The colours are deep on light, and mostly bright on dark.
                        .foregroundStyle(colorScheme == .dark ? color.labelOnSolidFill(in: .dark) : .white)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.22), value: isOn)
    }
}
