import Photos

/// The photos still to go through in one album scope, oldest first, and how
/// many there are in each month. It draws Home's timeline and its counts.
nonisolated struct PhotoTimeline: Sendable {
    struct Month: Sendable {
        /// Its first moment.
        let start: Date
        let count: Int
    }

    /// Every month from the first photo to the last, the empty ones too.
    let months: [Month]
    let busiestCount: Int
    private let dates: [Date]
    private let identifiers: [String]

    /// `photos` go from the oldest to the newest.
    init(photos: [(date: Date, identifier: String)], calendar: Calendar = .current, now: Date = .now) {
        dates = photos.map(\.date)
        identifiers = photos.map(\.identifier)

        var months: [Month] = []
        var month = photos.first.flatMap { calendar.dateInterval(of: .month, for: $0.date) }
        var count = 0
        for date in dates {
            // A camera with its clock wrong can date a photo years from now:
            // those go in the last month, instead of a long empty stretch.
            while let current = month, date >= current.end, current.end <= now {
                months.append(Month(start: current.start, count: count))
                count = 0
                month = calendar.dateInterval(of: .month, for: current.end)
            }
            count += 1
        }
        if let month { months.append(Month(start: month.start, count: count)) }
        self.months = months
        busiestCount = months.map(\.count).max() ?? 0
    }

    var firstDate: Date? { dates.first }

    /// How many are left from a date on.
    func count(from date: Date) -> Int { dates.count - index(of: date) }

    /// The first few from a date on.
    func identifiers(from date: Date, limit: Int) -> [String] {
        Array(identifiers[index(of: date)...].prefix(limit))
    }

    /// The month a date is in, or the closest one.
    func monthIndex(of date: Date) -> Int {
        max((months.firstIndex { $0.start > date } ?? months.count) - 1, 0)
    }

    /// The place of the first photo that isn't before a date.
    private func index(of date: Date) -> Int {
        var low = 0, high = dates.count
        while low < high {
            let middle = (low + high) / 2
            if dates[middle] < date { low = middle + 1 } else { high = middle }
        }
        return low
    }
}

extension PhotoLibraryService {
    /// Walks the whole scope, so call it off the main thread. Leaves out photos
    /// dated before 2000, as `photoDateRange` does.
    nonisolated func timeline(inAlbum albumIdentifier: String?, excluding excludedIDs: Set<String>) -> PhotoTimeline {
        PhotoTimeline(photos: datedPhotos(inAlbum: albumIdentifier, excluding: excludedIDs))
    }

    /// The same photos, one by one, from the oldest to the newest.
    nonisolated func datedPhotos(
        inAlbum albumIdentifier: String?, excluding excludedIDs: Set<String>
    ) -> [(date: Date, identifier: String)] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let result = Self.scopedAssets(
            inAlbum: albumIdentifier,
            matching: NSPredicate(format: "creationDate >= %@", Self.oldestPlausibleDate as NSDate),
            options: options
        )

        var photos: [(date: Date, identifier: String)] = []
        photos.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, stop in
            // Nobody is waiting for this one any more.
            if Task.isCancelled { return stop.pointee = true }
            let identifier = asset.localIdentifier
            guard let date = asset.creationDate, !excludedIDs.contains(identifier) else { return }
            photos.append((date, identifier))
        }
        return photos
    }

    /// Older dates are corrupted ones, like images saved from the web.
    nonisolated static let oldestPlausibleDate = Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1))!
}
