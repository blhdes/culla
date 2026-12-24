import SwiftUI

/// Home while Culla opens the library: the start point, the timeline and the
/// buttons, each one in its place.
struct HomeSkeleton: View {
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 34

    // Calm, like the months of a real library.
    private static let months: [CGFloat] = (0..<48).map { month in
        let wave: Double = sin(Double(month) * 0.9) * 0.16
        let swell: Double = sin(Double(month) * 0.37) * 0.22
        return CGFloat(0.5 + wave + swell)
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            startPoint
            Spacer()
            buttons
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .skeleton("Loading your library...")
    }

    private var startPoint: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                SkeletonLine(width: 112, font: .footnote)
                SkeletonLine(width: 250, font: .system(size: min(titleSize, 44), weight: .semibold, design: .rounded))
                SkeletonLine(width: 180)
                    .frame(minHeight: 28)
            }
            .padding(.horizontal, 4)
            HStack(spacing: 8) {
                ForEach([104, 92, 98] as [CGFloat], id: \.self) { width in
                    Capsule().fill(Skeleton.fill).frame(maxWidth: width).frame(height: 38)
                }
            }
            // The timeline and its line of text.
            VStack(alignment: .leading, spacing: 6) {
                SkeletonBars(bars: Self.months, share: 0.69)
                    .frame(height: 34)
                    .padding(.top, 10)
                    .frame(height: 62, alignment: .top)
                SkeletonLine(width: 130, font: .footnote)
                    .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10)
                .fill(Skeleton.fill)
                .frame(height: 46)
            HStack(spacing: 12) {
                Capsule().fill(Skeleton.fill).frame(width: 52)
                Capsule().fill(Skeleton.fill)
            }
            .frame(height: 50)
        }
        .padding(.horizontal)
        .padding(.bottom, 12)
    }
}
