import Foundation
import SwiftData

/// What Insights shows about the library, read once each time it opens.
nonisolated struct InsightsSnapshot: Sendable {
    /// One bar of the library strip: a month, or three in a very long library.
    struct Period: Sendable {
        /// The first moment of its first and its last month.
        let start: Date
        var lastMonth: Date
        var sorted: Int
        var left: Int
    }

    struct GalleryShare: Sendable, Identifiable {
        let id: UUID
        let name: String
        let iconName: String
        let colorHex: String
        let albumIdentifier: String?
        let count: Int
        /// Sorted by hand in the last seven days.
        let thisWeek: Int
    }

    var periods: [Period] = []
    /// Sorted by hand, not the imported ones.
    var sorted = 0
    /// In Culla's trash: already seen, still in the iPhone.
    var inTrash = 0
    /// Not seen yet. Home counts them the same way.
    var left = 0
    /// How many were sorted each day, by its midnight.
    var sortedByDay: [Date: Int] = [:]
    /// The fullest first, without the empty ones.
    var galleries: [GalleryShare] = []

    /// Goes through the whole library, so call it off the main thread.
    static func read(from container: ModelContainer, photoService: PhotoLibraryService, now: Date = .now) throws -> InsightsSnapshot {
        let context = ModelContext(container)
        let calendar = Calendar.current
        var snapshot = InsightsSnapshot()

        let sorted = try context.fetch(FetchDescriptor<SortedPhoto>(predicate: #Predicate { !$0.isImported }))
        let trash = Set(try context.fetch(FetchDescriptor<DismissedPhoto>()).map(\.assetIdentifier))
        snapshot.sorted = sorted.count
        snapshot.inTrash = trash.count

        let weekStart = firstDay(ofLast: 7, now: now)
        var newInGallery: [UUID: Int] = [:]
        for photo in sorted {
            snapshot.sortedByDay[calendar.startOfDay(for: photo.sortedAt), default: 0] += 1
            guard photo.sortedAt >= weekStart, let gallery = photo.gallery else { continue }
            newInGallery[gallery.id, default: 0] += 1
        }

        snapshot.galleries = try context.fetch(FetchDescriptor<Gallery>()).map { gallery in
            let id = gallery.id
            // The database counts them: an imported gallery can have thousands.
            let count = try context.fetchCount(FetchDescriptor<SortedPhoto>(predicate: #Predicate { $0.gallery?.id == id }))
            return GalleryShare(
                id: id, name: gallery.name, iconName: gallery.iconName, colorHex: gallery.colorHex,
                albumIdentifier: gallery.albumIdentifier, count: count,
                thisWeek: newInGallery[id] ?? 0
            )
        }
        .filter { $0.count > 0 }
        .sorted { ($1.count, $0.name) < ($0.count, $1.name) }

        let photos = photoService.datedPhotos(inAlbum: nil, excluding: trash)
        let done = Set(sorted.map(\.assetIdentifier))
        let whole = PhotoTimeline(photos: photos, now: now)
        let left = PhotoTimeline(photos: photos.filter { !done.contains($0.identifier) }, now: now)
        snapshot.left = left.count(from: .distantPast)
        snapshot.periods = periods(whole: whole, left: left, calendar: calendar)
        return snapshot
    }

    /// Midnight of the first of the last few days, today included.
    static func firstDay(ofLast days: Int, now: Date = .now) -> Date {
        let today = Calendar.current.startOfDay(for: now)
        return Calendar.current.date(byAdding: .day, value: 1 - days, to: today) ?? today
    }

    /// Over ten years, month by month, the bars would be thinner than a point.
    private static let mostMonths = 120

    private static func periods(whole: PhotoTimeline, left: PhotoTimeline, calendar: Calendar) -> [Period] {
        let leftByMonth = Dictionary(left.months.map { ($0.start, $0.count) }, uniquingKeysWith: +)
        let isLong = whole.months.count > mostMonths
        var periods: [Period] = []
        for month in whole.months {
            let left = leftByMonth[month.start] ?? 0
            // January, April, July and October start another bar.
            let startsBar = !isLong || calendar.component(.month, from: month.start) % 3 == 1
            if startsBar || periods.isEmpty {
                periods.append(Period(start: month.start, lastMonth: month.start, sorted: month.count - left, left: left))
            } else {
                periods[periods.count - 1].lastMonth = month.start
                periods[periods.count - 1].sorted += month.count - left
                periods[periods.count - 1].left += left
            }
        }
        return periods
    }
}
