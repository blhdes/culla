import SwiftUI
import SwiftData

/// How much of the library is done, and what's been sorted lately.
///
/// Chosen in the workshop on 2026-12-24. Its values are in the vault:
/// Projects/Culla/Culla.md.
struct InsightsView: View {
    @AppStorage("totalDeletedPhotos") private var totalDeleted = 0
    @AppStorage("totalSkippedPhotos") private var totalSkipped = 0
    @AppStorage("totalFavouritedPhotos") private var totalFavourited = 0
    @AppStorage("totalReclaimedBytes") private var totalReclaimedBytes = 0.0
    @AppStorage("statusBarVisible") private var statusBarVisible = false

    @State private var viewModel = InsightsViewModel()
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = viewModel.snapshot {
                    if snapshot.sorted + snapshot.inTrash + totalDeleted == 0 {
                        emptyState
                    } else {
                        stats(snapshot)
                    }
                } else {
                    InsightsSkeleton()
                }
            }
            .animation(.easeOut(duration: 0.3), value: viewModel.snapshot == nil)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemBackground).ignoresSafeArea())
            .navigationTitle("Insights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .task { await viewModel.load(from: modelContext.container, photoService: .shared) }
        }
        .statusBarHidden(!statusBarVisible)
    }

    private var emptyState: some View {
        VStack(spacing: 24) {
            HeroIconTile(systemName: "chart.line.uptrend.xyaxis", pulse: true)
            Text("Start sorting to see\nyour progress here")
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func stats(_ snapshot: InsightsSnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                InsightsProgress(
                    hasLibrary: !snapshot.periods.isEmpty,
                    reviewed: snapshot.sorted + snapshot.inTrash + totalDeleted,
                    left: snapshot.left,
                    sorted: snapshot.sorted,
                    timeToFinish: viewModel.timeToFinish()
                )
                if !snapshot.periods.isEmpty {
                    InsightsLibrary(periods: snapshot.periods, left: snapshot.left)
                }
                InsightsWeek(sortedByDay: snapshot.sortedByDay, deletedByDay: viewModel.deletedByDay)
                InsightsFigures(
                    sorted: snapshot.sorted,
                    deleted: totalDeleted,
                    reclaimedBytes: Int64(totalReclaimedBytes),
                    streak: viewModel.currentStreak,
                    bestStreak: viewModel.longestStreak,
                    favourited: totalFavourited,
                    skipped: totalSkipped
                )
                if !snapshot.galleries.isEmpty {
                    InsightsGalleries(galleries: snapshot.galleries)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - How much is done

private struct InsightsProgress: View {
    /// Without access to the photos there's nothing to compare with.
    let hasLibrary: Bool
    let reviewed: Int
    let left: Int
    let sorted: Int
    let timeToFinish: DateComponents?

    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 92

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(hasLibrary ? share : sorted.formatted())
                .font(.system(size: min(numberSize, 116), weight: .semibold, design: .rounded))
                .tracking(-2.5)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                // The number brings its own air on every side.
                .padding(.leading, -4)
                .padding(.vertical, -10)
            Group {
                if hasLibrary {
                    Text(LocalizedStringResource("insights.reviewed", defaultValue: "of your library, reviewed"))
                } else {
                    Text("photos sorted")
                }
            }
            .font(.system(.title3, design: .rounded).weight(.semibold))
            .padding(.top, 8)
            if hasLibrary {
                Text(details)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .padding(.top, 5)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("insights.progress")
    }

    private var share: String {
        // Rounded down, so it only says 100 % when nothing is left. The first
        // sessions in a big library show their decimal instead of a zero.
        let share = Double(reviewed) / Double(max(reviewed + left, 1))
        let decimals = share < 0.1 ? 1 : 0
        return max(share, 0.001).formatted(.percent.precision(.fractionLength(0...decimals)).rounded(rule: .down))
    }

    private var details: String {
        guard left > 0 else { return String(localized: "insights.nothingLeft", defaultValue: "Nothing left to go through.") }
        let left = String(localized: "insights.left", defaultValue: "\(left) photos to go.")
        guard let time = timeToFinish.flatMap(Self.duration.string(from:)) else { return left }
        return left + " " + String(localized: "insights.pace", defaultValue: "At your pace, \(time).")
    }

    private static let duration: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.month, .weekOfMonth]
        return formatter
    }()
}

// MARK: - The library, month by month

private struct InsightsLibrary: View {
    // Worked out once, not for every bar that goes by under the finger.
    private let periods: [InsightsSnapshot.Period]
    private let bars: [InsightsBar]
    private let labels: [InsightsBars.AxisLabel]
    private let spoken: [String]
    private let summary: String

    @State private var picked: Int?
    @Environment(\.colorScheme) private var colorScheme

    init(periods: [InsightsSnapshot.Period], left: Int) {
        self.periods = periods
        let current = StartPointMemory.place(inAlbum: nil).flatMap { place in periods.lastIndex { $0.start <= place } }
        bars = periods.enumerated().map { InsightsBar(lower: $1.sorted, upper: $1.left, isNow: $0 == current) }
        let years = Self.years(of: periods)
        labels = Self.labels(for: years, bars: periods.count)
        spoken = years.map { String($0.number) + ": " + Self.counts(sorted: $0.sorted, left: $0.left) }
        summary = Self.summary(years: years, left: left)
    }

    var body: some View {
        InsightsSection(title: "Your library", summary: summary, picked: picked.map { describe(periods[$0]) }) {
            VStack(alignment: .leading, spacing: 12) {
                InsightsBars(
                    bars: bars, labels: labels, upperOpacity: upperOpacity,
                    height: 104, spoken: spoken, picked: $picked
                )
                InsightsLegend(
                    lower: "Sorted", upper: LocalizedStringResource("insights.toGo", defaultValue: "To go"),
                    upperOpacity: upperOpacity
                )
            }
        }
    }

    private var upperOpacity: Double { colorScheme == .dark ? 0.27 : 0.17 }

    private struct Year {
        let number: Int
        var bars: Range<Int>
        var sorted: Int
        var left: Int
    }

    private static func years(of periods: [InsightsSnapshot.Period]) -> [Year] {
        var years: [Year] = []
        for (index, period) in periods.enumerated() {
            let number = Calendar.current.component(.year, from: period.start)
            if years.last?.number == number {
                years[years.count - 1].bars = years[years.count - 1].bars.lowerBound..<(index + 1)
                years[years.count - 1].sorted += period.sorted
                years[years.count - 1].left += period.left
            } else {
                years.append(Year(number: number, bars: index..<(index + 1), sorted: period.sorted, left: period.left))
            }
        }
        return years
    }

    /// One under each year, or fewer in a long library: there's room for about nine.
    private static func labels(for years: [Year], bars: Int) -> [InsightsBars.AxisLabel] {
        let step = max(1, Int((Double(years.count) / 9).rounded(.up)))
        let barsPerLabel = Double(bars) / 9
        return years.enumerated().compactMap { index, year in
            // From the last one back. A year with few months may be too narrow for its name.
            guard (years.count - 1 - index).isMultiple(of: step),
                  years.count == 1 || step > 1 || Double(year.bars.count) >= barsPerLabel * 0.6 else { return nil }
            let text = years.count > 5 ? "’" + String(String(year.number).suffix(2)) : String(year.number)
            return .init(place: Double(year.bars.lowerBound + year.bars.upperBound) / 2, text: text)
        }
    }

    private static func summary(years: [Year], left: Int) -> String {
        // The last year with nearly all of what's left from there on.
        var after = 0
        for year in years.reversed() {
            after += year.left
            guard left > 0, Double(after) >= Double(left) * 0.85 else { continue }
            guard year.number != years.first?.number else { break }
            return String(localized: "insights.leftSince", defaultValue: "Almost everything left is from \(String(year.number)) on")
        }
        return String(localized: "insights.tapABar", defaultValue: "Tap a bar to see its photos")
    }

    private func describe(_ period: InsightsSnapshot.Period) -> String {
        let name = period.start == period.lastMonth
            ? period.start.formatted(.dateTime.month(.wide).year())
            : (period.start..<period.lastMonth).formatted(.interval.month(.abbreviated).year())
        return name + ": " + Self.counts(sorted: period.sorted, left: period.left)
    }

    private static func counts(sorted: Int, left: Int) -> String {
        [String(localized: "\(sorted) sorted"), String(localized: "\(left) to go")].joined(separator: ", ")
    }
}

// MARK: - The last seven days

private struct InsightsWeek: View {
    private struct Day {
        let date: Date
        let sorted: Int
        let deleted: Int
    }

    private let days: [Day]
    @State private var picked: Int?
    @Environment(\.colorScheme) private var colorScheme

    init(sortedByDay: [Date: Int], deletedByDay: [Date: Int]) {
        let first = InsightsSnapshot.firstDay(ofLast: 7)
        days = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: first) }.map {
            Day(date: $0, sorted: sortedByDay[$0] ?? 0, deleted: deletedByDay[$0] ?? 0)
        }
    }

    var body: some View {
        InsightsSection(title: "Last 7 days", summary: summary, picked: picked.map { describe(days[$0], weekday: .abbreviated) }) {
            VStack(alignment: .leading, spacing: 12) {
                InsightsBars(
                    bars: days.indices.map { InsightsBar(lower: days[$0].sorted, upper: days[$0].deleted, isNow: $0 == days.count - 1) },
                    labels: days.indices.map(label),
                    upperOpacity: upperOpacity, isDetailed: true,
                    height: 112, spoken: days.map { describe($0, weekday: .wide) }, picked: $picked
                )
                InsightsLegend(lower: "Sorted", upper: "Deleted", upperOpacity: upperOpacity)
            }
        }
    }

    private var upperOpacity: Double { colorScheme == .dark ? 0.5 : 0.42 }

    private var summary: String {
        let reviewed = days.reduce(0) { $0 + $1.sorted + $1.deleted }
        return String(localized: "\(reviewed) photos reviewed")
    }

    private func label(_ index: Int) -> InsightsBars.AxisLabel {
        let isToday = index == days.count - 1
        return .init(
            place: Double(index) + 0.5,
            text: isToday ? String(localized: "Today") : days[index].date.formatted(.dateTime.weekday(.abbreviated)),
            isStrong: isToday
        )
    }

    private func describe(_ day: Day, weekday: Date.FormatStyle.Symbol.Weekday) -> String {
        day.date.formatted(.dateTime.weekday(weekday).day()) + ": "
            + [String(localized: "\(day.sorted) sorted"), String(localized: "\(day.deleted) deleted")].joined(separator: ", ")
    }
}

// MARK: - The figures

private struct InsightsFigures: View {
    let sorted: Int
    let deleted: Int
    let reclaimedBytes: Int64
    let streak: Int
    let bestStreak: Int
    let favourited: Int
    let skipped: Int

    /// Three in a row, and fewer with large text.
    @ScaledMetric(relativeTo: .title2) private var narrowest: CGFloat = 96

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: narrowest), spacing: 12, alignment: .leading)], alignment: .leading, spacing: 22) {
            InsightsFigure(value: sorted.formatted(), name: name("Sorted"), identifier: "insights.sorted")
            InsightsFigure(value: deleted.formatted(), name: name("Deleted"), identifier: "insights.deleted")
            InsightsFigure(
                value: reclaimedBytes.formatted(.byteCount(style: .file, spellsOutZero: false)),
                name: name("reclaimed"), identifier: "insights.reclaimed"
            )
            InsightsFigure(
                value: Duration.seconds(streak * 86_400).formatted(.units(allowed: [.days], width: .wide)),
                name: streakName, identifier: "insights.streak"
            )
            InsightsFigure(value: favourited.formatted(), name: name("Favourited"), identifier: "insights.favourited")
            InsightsFigure(value: skipped.formatted(), name: name("Skipped"), identifier: "insights.skipped")
        }
    }

    /// With the best one ever, unless it's the one going on.
    private var streakName: String {
        guard bestStreak > streak else { return String(localized: "insights.inARow", defaultValue: "in a row") }
        return String(localized: "insights.bestStreak", defaultValue: "in a row, best \(bestStreak)")
    }

    /// They follow a number, so they don't start with a capital.
    private func name(_ key: String.LocalizationValue) -> String {
        String(localized: key).localizedLowercase
    }
}

// MARK: - The galleries

private struct InsightsGalleries: View {
    private let galleries: [InsightsSnapshot.GalleryShare]
    private let tiles: [GalleryMosaic.Tile]
    @State private var picked: Int?

    init(galleries: [InsightsSnapshot.GalleryShare]) {
        self.galleries = galleries
        tiles = GalleryMosaic.tiles(for: galleries)
    }

    var body: some View {
        InsightsSection(title: "Your galleries", summary: summary, picked: picked.map { describe(tiles[$0]) }) {
            GalleryMosaic(tiles: tiles, picked: $picked)
        }
    }

    private var summary: String {
        guard let top = galleries.max(by: { $0.thisWeek < $1.thisWeek }), top.thisWeek > 0 else {
            return String(localized: "\(galleries.count) galleries")
        }
        return String(localized: "insights.growsMost", defaultValue: "\(top.name) grows the most: \(top.thisWeek) this week")
    }

    private func describe(_ tile: GalleryMosaic.Tile) -> String {
        let all = galleries.reduce(0) { $0 + $1.count }
        let share = (Double(tile.count) / Double(max(all, 1))).formatted(.percent.precision(.fractionLength(0)))
        return tile.name + ": " + [String(localized: "\(tile.count) photos"), share].joined(separator: ", ")
    }
}
