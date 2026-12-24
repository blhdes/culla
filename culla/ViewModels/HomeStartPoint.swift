import Foundation
import SwiftData

/// Where the next session starts: the shortcuts Home offers, what's picked,
/// and how many photos are left from there.
@Observable
final class HomeStartPoint {
    private(set) var album: String?
    /// Nil while it's being counted. Everything else works meanwhile.
    private(set) var timeline: PhotoTimeline?
    private(set) var resumeDate: Date?
    private(set) var newSince: Date?
    private(set) var newCount = 0
    private(set) var choice: StartChoice = .preset(.oldest)
    /// Until something is tapped, Home may still change its own suggestion.
    private var isTouched = false

    init() { startOver(inAlbum: nil) }

    // MARK: - Picking

    func pick(_ choice: StartChoice) {
        self.choice = choice
        isTouched = true
    }

    /// Another album: its own place, and nothing picked yet.
    func startOver(inAlbum album: String?) {
        self.album = album
        timeline = nil
        newCount = 0
        isTouched = false
        readMemory()
        choice = suggestion
    }

    // MARK: - What there is

    var presets: [StartPreset] {
        StartPreset.allCases.filter { isAvailable($0) }
    }

    private func isAvailable(_ preset: StartPreset) -> Bool {
        switch preset {
        case .resume: return resumeDate != nil
        case .newPhotos: return newCount > 0
        case .oldest: return true
        }
    }

    /// Going on where it was. If nothing is left there, the new photos; if
    /// there are none either, or nobody has been here yet, from the start.
    private var suggestion: StartChoice {
        // This album's name is «From the very first photo».
        guard album != PhoneAlbum.unsortedIdentifier, resumeDate != nil else { return .preset(.oldest) }
        if timeline == nil || remaining(from: .preset(.resume)) != 0 { return .preset(.resume) }
        return .preset(newCount > 0 ? .newPhotos : .oldest)
    }

    /// The clutter deck finds its photos while swiping: nobody knows how many there are.
    private var isCountKnown: Bool { album != PhoneAlbum.clutterIdentifier }

    private func readMemory() {
        resumeDate = StartPointMemory.place(inAlbum: album)
        newSince = StartPointMemory.newSince(inAlbum: album)
    }

    // MARK: - Where it is

    /// The date the deck starts from.
    var startDate: Date { date(of: choice) }

    private func date(of choice: StartChoice) -> Date {
        let first = timeline?.firstDate ?? PhotoLibraryService.oldestPlausibleDate
        switch choice {
        case .preset(.resume): return resumeDate ?? first
        case .preset(.newPhotos): return newSince ?? first
        case .preset(.oldest): return first
        case .month(let date), .photo(let date): return date
        case .day(let date): return Calendar.current.startOfDay(for: date)
        }
    }

    /// Nil while it isn't known.
    var remaining: Int? { remaining(from: choice) }

    private func remaining(from choice: StartChoice) -> Int? {
        guard isCountKnown, let timeline else { return nil }
        return timeline.count(from: date(of: choice))
    }

    /// The first photos of the session.
    var firstPhotos: [String] {
        timeline?.identifiers(from: startDate, limit: 3) ?? []
    }

    /// The new photos, with others still waiting before them: the place stays there.
    var keepsPlace: Bool {
        choice == .preset(.newPhotos) && (remaining(from: .preset(.resume)) ?? 0) > newCount && resumeDate != nil
    }

    // MARK: - Counting

    /// Counts what's left in the background, on its own database context.
    func count(with container: ModelContainer, photoService: PhotoLibraryService) async {
        let album = album
        // Before counting: a photo taken meanwhile is new.
        StartPointMemory.homeOpened()
        let count = Task.detached(priority: .userInitiated) {
            photoService.timeline(inAlbum: album, excluding: Self.alreadyDone(in: container))
        }
        let counted = await withTaskCancellationHandler { await count.value } onCancel: { count.cancel() }
        guard !Task.isCancelled, album == self.album else { return }

        timeline = counted
        readMemory()
        newCount = isCountKnown ? newSince.map { counted.count(from: $0) } ?? 0 : 0
        if newCount == 0, album == nil { StartPointMemory.nothingNewLeft() }

        let isGone = if case .preset(let preset) = choice { !isAvailable(preset) } else { false }
        if !isTouched || isGone { choice = suggestion }
    }

    /// Photos sorted by hand or in the trash: the deck leaves them out too.
    private nonisolated static func alreadyDone(in container: ModelContainer) -> Set<String> {
        let context = ModelContext(container)
        do {
            var sorted = FetchDescriptor<SortedPhoto>(predicate: #Predicate { !$0.isImported })
            sorted.propertiesToFetch = [\.assetIdentifier]
            var dismissed = FetchDescriptor<DismissedPhoto>()
            dismissed.propertiesToFetch = [\.assetIdentifier]
            return Set(try context.fetch(sorted).map(\.assetIdentifier))
                .union(try context.fetch(dismissed).map(\.assetIdentifier))
        } catch {
            print("culla: Couldn't read which photos are done, Home counts them all: \(error)")
            return []
        }
    }
}
