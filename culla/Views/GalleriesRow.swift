import SwiftUI

/// One gallery in the Galleries list. Tapping the circle turns it on or off
/// for swiping; in Edit mode the name becomes a text field.
struct GalleriesRow: View {
    @Bindable var gallery: Gallery
    /// Selected for swiping.
    let isActive: Bool
    /// The gallery's own colour, or the app accent in "accent" sidebar mode.
    let color: Color
    let isEditing: Bool
    let onToggleSelection: () -> Void
    let onSubmitName: () -> Void

    var body: some View {
        // Active = selected for swiping. Only its box takes the gallery's colour;
        // the row stays plain glass, and the ones that are off step back in grey.
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        HStack(spacing: 14) {
            if isEditing {
                Circle()
                    .fill(color)
                    .frame(width: 12, height: 12)
            } else {
                Button { onToggleSelection() } label: {
                    GalleryCheck(isOn: isActive, color: color)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Use \(gallery.name) for swiping")
                .accessibilityAddTraits(isActive ? .isSelected : [])
            }

            let labelColor: Color = isActive || isEditing ? .primary : .secondary

            if isEditing {
                TextField("Gallery name", text: $gallery.name)
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .foregroundStyle(labelColor)
                    .onSubmit {
                        onSubmitName()
                    }
            } else {
                Text(gallery.name)
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .foregroundStyle(labelColor)
            }

            Spacer()

            Text("\(gallery.sortedPhotos.count)")
                .font(.system(.subheadline, design: .rounded).weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityLabel("\(gallery.sortedPhotos.count) photos")
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .glassSurface(in: shape)
        .overlay(shape.strokeBorder(.white.opacity(0.06), lineWidth: 1))
        .animation(.snappy(duration: 0.25), value: isActive)
    }
}
