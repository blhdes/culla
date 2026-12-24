import SwiftUI

/// Home's shortcuts, in one row. Where they don't fit (long languages, big
/// text) they lose their icons first, and go down to a second row if it's
/// still not enough. Their words are never cut.
struct StartPresetChips: View {
    let start: HomeStartPoint

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { chips(withIcons: true) }
            HStack(spacing: 8) { chips(withIcons: false) }
            WrappingRows(spacing: 8) { chips(withIcons: false) }
        }
        .animation(.snappy(duration: 0.22), value: start.choice)
    }

    private func chips(withIcons: Bool) -> some View {
        ForEach(start.presets) { preset in
            StartPresetChip(
                preset: preset,
                badge: preset == .newPhotos ? start.newCount : nil,
                hasIcon: withIcons,
                isSelected: start.choice == .preset(preset)
            ) {
                Haptics.monthTick()
                start.pick(.preset(preset))
            }
        }
    }
}

private struct StartPresetChip: View {
    let preset: StartPreset
    let badge: Int?
    let hasIcon: Bool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if hasIcon {
                    Image(systemName: icon)
                        .font(.footnote.weight(.semibold))
                }
                Text(name)
                    .font(.subheadline.weight(.medium))
                if let badge {
                    Text(badge, format: .number.notation(.compactName))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(label.opacity(0.14), in: Capsule())
                }
            }
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(label)
            .padding(.horizontal, 14)
            .frame(minHeight: 38)
            .contentShape(Capsule())
            .chipSurface(isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("home.preset.\(preset.rawValue)")
    }

    private var label: Color { isSelected ? Color(.systemBackground) : .primary }

    private var name: LocalizedStringResource {
        switch preset {
        case .resume: return LocalizedStringResource("start.chip.resume", defaultValue: "Continue")
        case .newPhotos: return LocalizedStringResource("start.chip.new", defaultValue: "New")
        case .oldest: return LocalizedStringResource("start.chip.oldest", defaultValue: "Oldest")
        }
    }

    private var icon: String {
        switch preset {
        case .resume: return "arrow.clockwise"
        case .newPhotos: return "photo.badge.plus"
        case .oldest: return "backward.end"
        }
    }
}

private extension View {
    /// Solid ink for the one picked, glass for the rest.
    @ViewBuilder
    func chipSurface(isSelected: Bool) -> some View {
        if isSelected {
            background(Color.ink, in: Capsule())
        } else {
            glassSurface(in: Capsule(), interactive: true)
                .overlay(Capsule().strokeBorder(.white.opacity(0.06), lineWidth: 1))
        }
    }
}

/// Lays its pieces in rows from the left, starting another one when the next doesn't fit.
private struct WrappingRows: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return frames
    }
}
