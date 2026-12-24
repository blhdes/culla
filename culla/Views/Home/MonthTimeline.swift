import SwiftUI

/// A tape with one bar per month, as tall as the photos left in it. Dragging
/// it past the needle picks the month to start from; tapping a bar goes there.
struct MonthTimeline: View {
    let timeline: PhotoTimeline
    /// The month Home is on, which can also change from outside the tape.
    let selected: Int
    /// The month with the dot below: where the last session was left.
    let marked: Int?
    let onPick: (PhotoTimeline.Month) -> Void

    /// Where the tape is, in months. It has decimals while it moves.
    @State private var position: Double = 0
    @State private var drag: Drag?
    @GestureState private var isTouching = false
    /// What's really on screen, also halfway through an animation.
    @State private var shown = ShownPosition()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @HasPhotoWall private var hasPhotoWall
    @ScaledMetric(relativeTo: .caption2) private var yearSize: CGFloat = 10

    private struct Drag {
        let start: Double
        var month: Int
    }

    var body: some View {
        GeometryReader { geo in
            MonthTape(
                position: position, timeline: timeline, marked: marked,
                yearSize: min(yearSize, 14), isOverPhotos: hasPhotoWall, shown: shown
            )
            .contentShape(Rectangle())
            .gesture(scrub(width: geo.size.width).updating($isTouching) { _, isTouching, _ in isTouching = true })
        }
        .frame(height: MonthTape.height)
        .onAppear { position = Double(selected) }
        .onChange(of: isTouching) {
            // A call or Notification Centre can take the finger away, and then
            // the drag never ends: it would hold the tape for ever.
            guard !isTouching, let month = drag?.month else { return }
            drag = nil
            pick(month)
        }
        .onChange(of: selected) { _, month in
            guard drag == nil, month != Int(position.rounded()) else { return }
            move(to: month)
        }
        // Counted again: the same month may be at another place of the tape.
        .onChange(of: timeline.months.first?.start) { position = Double(selected) }
        .accessibilityElement()
        .accessibilityLabel("Timeline")
        .accessibilityValue(spokenMonth)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: pick(selected + 1)
            case .decrement: pick(selected - 1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("home.timeline")
    }

    private var spokenMonth: String {
        guard timeline.months.indices.contains(selected) else { return "" }
        let month = timeline.months[selected]
        return [month.start.formatted(.dateTime.month(.wide).year()), String(localized: "\(month.count) photos")].joined(separator: ", ")
    }

    // MARK: - Moving it

    private func scrub(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if drag == nil {
                    // Caught wherever it is, even if it was still moving.
                    drag = Drag(start: shown.position, month: Int(shown.position.rounded()))
                }
                guard let start = drag?.start, abs(value.translation.width) > 3 || position != start else { return }
                position = clamped(start - value.translation.width / MonthTape.step)
                let month = Int(position.rounded())
                guard month != drag?.month else { return }
                drag?.month = month
                Haptics.monthTick()
                onPick(timeline.months[month])
            }
            .onEnded { value in
                let start = drag?.start ?? position
                drag = nil
                let isTap = abs(value.translation.width) <= 3
                let target = isTap
                    ? start + (value.location.x - width / 2) / MonthTape.step
                    : start - value.predictedEndTranslation.width / MonthTape.step
                pick(Int(clamped(target).rounded()))
            }
    }

    private func clamped(_ position: Double) -> Double {
        min(max(position, 0), Double(max(timeline.months.count - 1, 0)))
    }

    private func pick(_ month: Int) {
        guard timeline.months.indices.contains(month) else { return }
        move(to: month)
        guard month != selected else { return }
        Haptics.monthTick()
        onPick(timeline.months[month])
    }

    private func move(to month: Int) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { position = Double(month) }
    }
}

/// Remembers the position of the last frame drawn.
private final class ShownPosition {
    var position: Double = 0
}

/// The drawing itself: `position` is always under the needle, in the middle.
private struct MonthTape: View, Animatable {
    var position: Double
    let timeline: PhotoTimeline
    let marked: Int?
    let yearSize: CGFloat
    let isOverPhotos: Bool
    let shown: ShownPosition

    // As chosen in the workshop (2026-12-24): barWidth 5, timelineHeight 44.
    static let barWidth: CGFloat = 5
    static let step: CGFloat = 7.25
    static let height: CGFloat = 62
    private static let top: CGFloat = 10
    private static let bottom: CGFloat = 44

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        let position = position
        shown.position = position
        return Canvas { context, size in
            draw(at: position, in: &context, size: size)
        }
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                        .init(color: .black, location: 0.86), .init(color: .clear, location: 1)],
                startPoint: .leading, endPoint: .trailing
            )
        }
    }

    private func draw(at position: Double, in context: inout GraphicsContext, size: CGSize) {
        let middle = size.width / 2
        let reach = Int(middle / Self.step) + 2
        let current = Int(position.rounded())
        let busiest = CGFloat(max(timeline.busiestCount, 1))
        let calendar = Calendar.current

        // Going from the whole library to a short album, the first frame still has
        // the old place, past the last month: `clamped` leaves nothing to draw.
        for index in timeline.months.indices.clamped(to: (current - reach)..<(current + reach)) {
            let month = timeline.months[index]
            let center = middle + (Double(index) - position) * Self.step
            let height = max(2, CGFloat(month.count) / busiest * (Self.bottom - Self.top))
            let bar = CGRect(x: center - Self.barWidth / 2, y: Self.bottom - height, width: Self.barWidth, height: height)
            context.fill(
                Path(roundedRect: bar, cornerRadius: min(2, height / 2)),
                with: .color(.primary.opacity(index >= current ? 0.86 : isOverPhotos ? 0.4 : 0.22))
            )
            if index == marked {
                context.fill(Path(ellipseIn: CGRect(x: center - 2.6, y: Self.bottom + 2, width: 5.2, height: 5.2)), with: .color(.primary))
            }
            if calendar.component(.month, from: month.start) == 1 {
                let year = Text(verbatim: String(calendar.component(.year, from: month.start)))
                    .font(.system(size: yearSize, weight: .semibold))
                    .foregroundStyle(.primary.opacity(isOverPhotos ? 0.88 : 0.6))
                context.draw(year, at: CGPoint(x: center, y: size.height), anchor: .bottom)
            }
        }

        context.fill(Path(CGRect(x: middle - 1, y: 2, width: 2, height: Self.bottom - 1)), with: .color(.primary))
        context.fill(Path(ellipseIn: CGRect(x: middle - 4.5, y: 0.5, width: 9, height: 9)), with: .color(.primary))
    }
}
