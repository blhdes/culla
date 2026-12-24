import SwiftUI

/// Insights before its numbers are ready. Same margins, heights and columns as
/// the real page, so nothing moves when they arrive.
struct InsightsSkeleton: View {
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 92
    @ScaledMetric(relativeTo: .title2) private var narrowestFigure: CGFloat = 96
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11

    // An invented library: calm at first, fuller at the end.
    private static let months: [CGFloat] = [
        0.22, 0.30, 0.18, 0.26, 0.42, 0.34, 0.24, 0.38, 0.52, 0.30, 0.28, 0.46, 0.36, 0.58, 0.40, 0.32,
        0.50, 0.66, 0.44, 0.38, 0.60, 0.48, 0.74, 0.54, 0.42, 0.64, 0.82, 0.56, 0.50, 0.70, 0.90, 0.62,
    ]
    private static let week: [CGFloat] = [0.46, 0.62, 0.38, 0.74, 0.54, 0.86, 0.60]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                progress
                section(bars: Self.months, height: 104)
                section(bars: Self.week, height: 112)
                figures
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollDisabled(true)
        .skeleton()
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkeletonLine(width: 176, font: .system(size: min(numberSize, 116), weight: .semibold, design: .rounded))
                .padding(.vertical, -10)
            SkeletonLine(width: 210, font: .system(.title3, design: .rounded))
                .padding(.top, 8)
            SkeletonLine(width: 260, font: .system(.subheadline, design: .rounded))
                .padding(.top, 5)
        }
    }

    private func section(bars: [CGFloat], height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                SkeletonLine(width: 118, font: .system(.headline, design: .rounded))
                SkeletonLine(width: 220, font: .system(.subheadline, design: .rounded))
            }
            VStack(alignment: .leading, spacing: 12) {
                SkeletonBars(bars: bars, share: 0.68)
                    .frame(height: height)
                    // The names below the bars.
                    .padding(.bottom, min(labelSize, 15) + 11)
                SkeletonLine(width: 150, font: .system(.footnote, design: .rounded))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var figures: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: narrowestFigure), spacing: 12, alignment: .leading)],
            alignment: .leading, spacing: 22
        ) {
            ForEach(0..<6, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 1) {
                    SkeletonLine(width: 62, font: .system(.title2, design: .rounded))
                    SkeletonLine(width: 78, font: .system(.footnote, design: .rounded))
                }
            }
        }
    }
}
