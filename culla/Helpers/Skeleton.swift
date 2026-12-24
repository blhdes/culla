import SwiftUI

/// What Culla shows while something loads: the shape of what's coming, in a
/// soft grey. There are no spinning wheels anywhere in the app.
enum Skeleton {
    /// The same grey as a photo that hasn't arrived, and it lets the photos
    /// behind Home show through.
    static let fill = Color(.systemFill)
}

extension View {
    /// Makes grey shapes wait: they come in softly, breathe slowly, and VoiceOver
    /// reads one single thing. What loads at once never gets to show them.
    func skeleton(_ label: LocalizedStringKey = "Loading…") -> some View {
        modifier(SkeletonWait(label: label))
    }
}

private struct SkeletonWait: ViewModifier {
    let label: LocalizedStringKey

    @State private var isShown = false
    @State private var isDim = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isDim ? 0.5 : 1)
            .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: isDim)
            .opacity(isShown ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: isShown)
            .task {
                do {
                    try await Task.sleep(for: .milliseconds(150))
                } catch {
                    return // It loaded first.
                }
                isShown = true
                isDim = !reduceMotion
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
    }
}

// MARK: - Shapes

/// Where a line of text will be. It takes the room of its font, so it grows
/// with the text size, and the grey is as tall as the letters.
struct SkeletonLine: View {
    let width: CGFloat
    var font: Font = .subheadline

    var body: some View {
        Text(verbatim: " ")
            .font(font)
            .frame(maxWidth: width, alignment: .leading)
            .overlay {
                GeometryReader { geo in
                    let height = geo.size.height * 0.62
                    RoundedRectangle(cornerRadius: min(12, height * 0.35), style: .continuous)
                        .fill(Skeleton.fill)
                        .frame(height: height)
                        .frame(maxHeight: .infinity)
                }
            }
    }
}

/// A row of bars that fills its place.
struct SkeletonBars: View {
    /// How tall each one is, from 0 to 1.
    let bars: [CGFloat]
    /// How much of its room each bar takes across. The rest is the gap.
    let share: CGFloat

    var body: some View {
        Canvas { context, size in
            let slot = size.width / CGFloat(max(bars.count, 1))
            let width = min(24, slot * share)
            let radius = min(4, width * 0.35)
            let corners = RectangleCornerRadii(topLeading: radius, topTrailing: radius)
            for (index, bar) in bars.enumerated() {
                let rect = CGRect(
                    x: CGFloat(index) * slot + (slot - width) / 2, y: size.height * (1 - bar),
                    width: width, height: size.height * bar
                )
                context.fill(Path(roundedRect: rect, cornerRadii: corners), with: .color(Skeleton.fill))
            }
        }
    }
}

/// Where one photo will be, as wide as the screen lets it.
struct PhotoSkeleton: View {
    /// Width by height. Most photos are taken upright.
    var aspectRatio: CGFloat = 3 / 4

    var body: some View {
        Rectangle()
            .fill(Skeleton.fill)
            .aspectRatio(aspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A screen of square photos, with the line that goes above them.
struct PhotoGridSkeleton: View {
    var columns = 3
    var spacing: CGFloat = 1.5
    var hasHeader = true

    var body: some View {
        VStack(spacing: 0) {
            if hasHeader {
                SkeletonLine(width: 96)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
            }
            GeometryReader { geo in
                let side = (geo.size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
                let rows = side > 0 ? Int((geo.size.height / (side + spacing)).rounded(.up)) : 0
                VStack(spacing: spacing) {
                    ForEach(0..<rows, id: \.self) { _ in
                        HStack(spacing: spacing) {
                            ForEach(0..<columns, id: \.self) { _ in
                                Skeleton.fill.frame(width: side, height: side)
                            }
                        }
                    }
                }
            }
            .clipped()
        }
    }
}
