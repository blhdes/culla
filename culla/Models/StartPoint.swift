import Foundation

/// The shortcuts on Home: where a session can start with one tap.
nonisolated enum StartPreset: String, CaseIterable, Identifiable {
    case resume
    case newPhotos
    case oldest

    var id: String { rawValue }
}

/// Where the next session starts, as picked on Home.
nonisolated enum StartChoice: Equatable {
    case preset(StartPreset)
    /// The first moment of a month, from the timeline.
    case month(Date)
    /// A day of the calendar: all of it counts, from midnight.
    case day(Date)
    /// The exact date of one photo of the grid.
    case photo(Date)
}

/// What Home remembers between sessions: how far the last one got in each
/// album, and since when a photo counts as new.
///
/// Written while swiping, not when the deck closes, so nothing is lost if iOS
/// closes Culla in the middle of a session.
nonisolated enum StartPointMemory {
    private static let placesKey = "startPoint.places"
    private static let newSeenKey = "startPoint.newSeen"
    private static let keepsPlaceKey = "startPoint.keepsPlace"
    private static let newSinceKey = "startPoint.newSince"
    private static let lastSessionKey = "startPoint.lastSession"
    /// The date wheel's own key, from before Home had shortcuts.
    private static let wheelKey = "lastSelectedDate"

    private static var store: UserDefaults { .standard }

    /// Every deck of the whole library shares one place. UserDefaults needs a name for it.
    private static func key(_ album: String?) -> String {
        guard let album, album != PhoneAlbum.unsortedIdentifier else { return "library" }
        return album
    }

    // MARK: - Where you left off

    /// The date of the card that was up when the last session of this album ended.
    static func place(inAlbum album: String?) -> Date? {
        if let place = dates(placesKey)[key(album)] { return place }
        // Someone coming from the wheel: the last day it was left on.
        guard key(album) == key(nil), let day = store.object(forKey: wheelKey) as? Date else { return nil }
        return Calendar.current.startOfDay(for: day)
    }

    static func remember(place: Date, inAlbum album: String?) {
        let list = store.bool(forKey: keepsPlaceKey) ? newSeenKey : placesKey
        var dates = dates(list)
        dates[key(album)] = place
        store.set(dates, forKey: list)
    }

    /// Set before each session. A look at the new photos mustn't lose the place
    /// of someone who is still years behind: only how far they got is written down.
    static func nextSession(keepsPlace: Bool) {
        store.set(keepsPlace, forKey: keepsPlaceKey)
    }

    private static func dates(_ list: String) -> [String: Date] {
        store.dictionary(forKey: list) as? [String: Date] ?? [:]
    }

    // MARK: - New photos

    /// Home is open. From the first time on, whatever is taken later is new,
    /// even if no session starts or Culla closes with the deck open.
    static func homeOpened(at date: Date = .now) {
        if store.object(forKey: newSinceKey) == nil { store.set(date, forKey: newSinceKey) }
    }

    static func sessionEnded(at date: Date = .now) {
        store.set(date, forKey: lastSessionKey)
        homeOpened(at: date)
    }

    /// Photos from this date on are new. Nil until Home has opened once.
    /// Going through some of the new ones moves it forward; a session anywhere
    /// else doesn't, so the rest stay new.
    static func newSince(inAlbum album: String?) -> Date? {
        guard let mark = store.object(forKey: newSinceKey) as? Date else { return nil }
        return [mark, place(inAlbum: album), dates(newSeenKey)[key(album)]].compactMap(\.self).max()
    }

    /// Nothing new is left in the whole library: from now on, new means after the last session.
    static func nothingNewLeft() {
        guard let mark = newSince(inAlbum: nil), let last = store.object(forKey: lastSessionKey) as? Date, last > mark else { return }
        store.set(last, forKey: newSinceKey)
    }
}
