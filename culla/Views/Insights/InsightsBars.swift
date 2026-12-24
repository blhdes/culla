import SwiftUI

/// One bar of Insights, in two parts: the solid one below, the soft one on top.
struct InsightsBar: Equatable {
    let lower: Int
    let upper: Int
    /// The one that wears the accent: today, or the month you're on.
    var isNow = false

    var total: Int { lower + upper }
}

/// A row of bars. Tapping one, or sliding a finger along them, picks it.
struct InsightsBars: View {
    struct AxisLabel {
        /// In bars from the left: 2.5 is the middle of the third one.
        let place: Double
        let text: String
        var isStrong = false
    }

    let bars: [InsightsBar]
    let labels: [AxisLabel]
    /// How strong the part on top is.
    let upperOpacity: Double
    /// Writes the number of the tallest bar, and a dot on the empty ones.
    var isDetailed = false
    let height: CGFloat
    /// What VoiceOver reads, piece by piece.
    let spoken: [String]
    @Binding var picked: Int?

    @Environment(\.appAccent) private var accent
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                draw(in: &context, size: size)
            }
            .contentShape(Rectangle())
            .onTapGesture { point in
                let bar = bar(at: point.x, width: geo.size.width)
                pick(bar == picked ? nil : bar)
            }
            .gesture(SidewaysPan { pick(bar(at: $0.x, width: geo.size.width)) })
        }
        .frame(height: height + axisHeight)
        .accessibilityElement()
        .accessibilityChildren {
            HStack {
                ForEach(Array(spoken.enumerated()), id: \.offset) { _, text in
                    Rectangle().accessibilityLabel(text)
                }
            }
        }
    }

    private var textSize: CGFloat { min(labelSize, 15) }
    private var axisHeight: CGFloat { textSize + 11 }

    // MARK: - Picking

    private func bar(at x: CGFloat, width: CGFloat) -> Int? {
        guard !bars.isEmpty, width > 0 else { return nil }
        return min(max(Int(x / width * CGFloat(bars.count)), 0), bars.count - 1)
    }

    private func pick(_ bar: Int?) {
        guard bar != picked else { return }
        Haptics.monthTick()
        picked = bar
    }

    // MARK: - Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        guard !bars.isEmpty else { return }
        let slot = size.width / CGFloat(bars.count)
        let width = min(24, slot * 0.68)
        let radius = min(4, width * 0.35)
        let gap: CGFloat = width > 8 ? 2 : 0.8
        let most = bars.map(\.total).max() ?? 0
        let numberHeight = isDetailed ? textSize + 7 : 0
        let scale = (height - numberHeight) / CGFloat(max(most, 1))
        let best = isDetailed && most > 0 ? bars.firstIndex { $0.total == most } : nil

        for (index, bar) in bars.enumerated() {
            var context = context
            if let picked, picked != index { context.opacity = 0.3 }
            let x = CGFloat(index) * slot + (slot - width) / 2

            if bar.total == 0 {
                if isDetailed {
                    let dot = CGRect(x: x + width / 2 - 2, y: height - 4, width: 4, height: 4)
                    context.fill(Path(ellipseIn: dot), with: .color(.primary.opacity(0.2)))
                }
                continue
            }

            // Even one photo has to be seen.
            let lower = bar.lower == 0 ? 0 : max(1.5, CGFloat(bar.lower) * scale)
            let space = lower == 0 ? 0 : gap
            let upper = bar.upper == 0 ? 0 : max(1.5, CGFloat(bar.upper) * scale - space)

            context.fill(
                column(x: x, bottom: height, width: width, height: lower, radius: upper == 0 ? radius : 0),
                with: .color(bar.isNow ? accent : .primary)
            )
            context.fill(
                column(x: x, bottom: height - lower - space, width: width, height: upper, radius: radius),
                with: .color(.primary.opacity(upperOpacity))
            )
            if index == best {
                context.draw(
                    axisText(bar.total.formatted(), isStrong: false),
                    at: CGPoint(x: x + width / 2, y: height - lower - space - upper - 5), anchor: .bottom
                )
            }
        }

        for label in labels {
            context.draw(
                axisText(label.text, isStrong: label.isStrong),
                at: CGPoint(x: CGFloat(label.place) * slot, y: size.height), anchor: .bottom
            )
        }
    }

    private func column(x: CGFloat, bottom: CGFloat, width: CGFloat, height: CGFloat, radius: CGFloat) -> Path {
        guard height > 0 else { return Path() }
        let radius = min(radius, height)
        return Path(
            roundedRect: CGRect(x: x, y: bottom - height, width: width, height: height),
            cornerRadii: RectangleCornerRadii(topLeading: radius, topTrailing: radius)
        )
    }

    private func axisText(_ text: String, isStrong: Bool) -> Text {
        Text(verbatim: text)
            .font(.system(size: textSize, weight: .semibold, design: .rounded))
            .foregroundStyle(isStrong ? .primary : .secondary)
    }
}

/// The two parts of the bars, with their names.
struct InsightsLegend: View {
    let lower: LocalizedStringResource
    let upper: LocalizedStringResource
    let upperOpacity: Double

    var body: some View {
        HStack(spacing: 16) {
            entry(lower, opacity: 1)
            entry(upper, opacity: upperOpacity)
        }
        .font(.system(.footnote, design: .rounded))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityHidden(true)
    }

    private func entry(_ name: LocalizedStringResource, opacity: Double) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.primary.opacity(opacity))
                .frame(width: 9, height: 9)
            Text(name)
        }
    }
}
