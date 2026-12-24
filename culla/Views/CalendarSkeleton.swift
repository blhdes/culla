import SwiftUI

/// The calendar before its photos are counted: the days of two months, with
/// the measures of `CalendarCollectionView` and `CalendarDayCell`.
struct CalendarSkeleton: View {
    var body: some View {
        // Taller than the screen on purpose: what doesn't fit is cut off below.
        Color.clear
            .overlay(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    week { _ in SkeletonLine(width: 22, font: .system(size: 11)) }
                        .frame(height: 28)
                        .padding(.top, 8)
                        .padding(.bottom, 4)
                    month(firstDay: 2, days: 31)
                    month(firstDay: 5, days: 30)
                }
                .padding(.horizontal, 16)
                .fixedSize(horizontal: false, vertical: true)
            }
            .clipped()
            .skeleton()
    }

    private func month(firstDay: Int, days: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SkeletonLine(width: 130, font: .system(size: 17, weight: .semibold))
                .frame(height: 40)
            ForEach(0..<((firstDay + days + 6) / 7), id: \.self) { row in
                week { column in
                    let day = row * 7 + column - firstDay
                    dayCell(hasPhotos: day % 5 != 3)
                        .opacity((0..<days).contains(day) ? 1 : 0)
                }
            }
        }
        .padding(.bottom, 16)
    }

    private func dayCell(hasPhotos: Bool) -> some View {
        VStack(spacing: 2) {
            SkeletonLine(width: 18, font: .system(size: 17))
                .frame(height: 32)
            RoundedRectangle(cornerRadius: 4)
                .fill(hasPhotos ? Skeleton.fill : .clear)
                .frame(height: 44)
        }
    }

    private func week(@ViewBuilder day: @escaping (Int) -> some View) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { column in
                day(column).frame(maxWidth: .infinity)
            }
        }
    }
}
