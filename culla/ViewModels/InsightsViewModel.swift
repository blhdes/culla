import Foundation
import SwiftData

@Observable
final class InsightsViewModel {
    /// Nil while it's being read.
    private(set) var snapshot: InsightsSnapshot?
    /// How many photos were deleted each day, by its midnight.
    private(set) var deletedByDay: [Date: Int] = [:]
    private(set) var longestStreak: Int = 0
    private(set) var currentStreak: Int = 0

    /// Reads the library and Culla's own records in the background.
    func load(from container: ModelContainer, photoService: PhotoLibraryService) async {
        // Its own context, to read what's saved and not what the screen has in memory.
        let days = ModelContext(container).fetchOrLog(FetchDescriptor<DailyStats>(), "the daily stats")
        deletedByDay = Dictionary(
            days.map { (Calendar.current.startOfDay(for: $0.date), $0.deletedCount) }, uniquingKeysWith: +
        )
        let read = await Task.detached(priority: .userInitiated) {
            do {
                return try InsightsSnapshot.read(from: container, photoService: photoService)
            } catch {
                print("culla: Couldn't read the numbers of Insights: \(error)")
                return InsightsSnapshot()
            }
        }.value
        calculateStreaks(from: Array(read.sortedByDay.keys))
        snapshot = read
    }

    // MARK: - Pace

    /// How long what's left would take at the pace of the last four weeks.
    /// Nil without a pace yet, or when it's so long that it says nothing.
    func timeToFinish(now: Date = .now) -> DateComponents? {
        guard let snapshot, snapshot.left > 0 else { return nil }
        let calendar = Calendar.current
        let firstDay = InsightsSnapshot.firstDay(ofLast: 28, now: now)
        let reviewed = snapshot.sortedByDay.merging(deletedByDay, uniquingKeysWith: +).filter { $0.value > 0 }
        let recent = reviewed.filter { $0.key >= firstDay }
        // One or two days aren't a pace.
        guard recent.count >= 3, let first = reviewed.keys.min() else { return nil }

        // Someone who started last week hasn't had four weeks yet.
        let daysSinceFirst = (calendar.dateComponents([.day], from: first, to: now).day ?? 0) + 1
        let perDay = Double(recent.values.reduce(0, +)) / Double(min(28, max(7, daysSinceFirst)))
        let days = Double(snapshot.left) / perDay
        switch days {
        case ..<98: return DateComponents(weekOfMonth: Int((days / 7).rounded(.up)))
        case ..<730: return DateComponents(month: Int((days / 30.4).rounded()))
        default: return nil
        }
    }

    // MARK: - Streaks

    /// Calculates longest and current sorting streaks from SortedPhoto dates.
    /// Groups by calendar day and finds consecutive-day runs.
    func calculateStreaks(from sortedDates: [Date]) {
        let calendar = Calendar.current
        let uniqueDays = Set(sortedDates.map { calendar.startOfDay(for: $0) })
        let sorted = uniqueDays.sorted()

        guard !sorted.isEmpty else {
            longestStreak = 0
            currentStreak = 0
            return
        }

        // Longest streak
        var maxRun = 1
        var run = 1
        for i in 1..<sorted.count {
            let gap = calendar.dateComponents([.day], from: sorted[i - 1], to: sorted[i]).day ?? 0
            if gap == 1 {
                run += 1
                maxRun = max(maxRun, run)
            } else {
                run = 1
            }
        }
        longestStreak = maxRun

        // Current streak — count backward from today
        let today = calendar.startOfDay(for: .now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!

        guard let lastDay = sorted.last, lastDay == today || lastDay == yesterday else {
            currentStreak = 0
            return
        }

        var streak = 1
        for i in stride(from: sorted.count - 2, through: 0, by: -1) {
            let gap = calendar.dateComponents([.day], from: sorted[i], to: sorted[i + 1]).day ?? 0
            if gap == 1 {
                streak += 1
            } else {
                break
            }
        }
        currentStreak = streak
    }
}
