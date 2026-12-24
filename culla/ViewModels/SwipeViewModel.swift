import SwiftUI
import SwiftData
import Photos

@Observable
final class SwipeViewModel {

    // MARK: - State

    var currentIdentifier: String? {
        didSet {
            #if DEBUG
            if let currentIdentifier, currentIdentifier != oldValue {
                PhotoQualitySpike.shared.cardShown(currentIdentifier)
                VideoHighlightSpike.shared.cardShown(currentIdentifier)
                GallerySuggestionSpike.shared.cardShown(currentIdentifier)
            }
            #endif
        }
    }
    var nextIdentifier: String?
    var isLoading = false
    var isEmpty = false

    // Progress
    private(set) var totalCount: Int = 0
    private(set) var processedCount: Int = 0

    // Current photo metadata
    var currentPhotoDate: Date?
    /// Nil when the card is a photo.
    var currentVideoDuration: TimeInterval?
    var currentPhotoIsFavorite: Bool = false

    // Focus Session tracking
    private(set) var sessionSortedCount: Int = 0
    private(set) var sessionDismissedCount: Int = 0
    private(set) var sessionGalleries: Set<UUID> = []

    // MARK: - Dependencies

    private let photoService: PhotoLibraryService
    private let modelContext: ModelContext
    private let startDate: Date
    private let albumIdentifier: String?
    private let isOnThisDay: Bool

    // MARK: - Queue

    private var identifierQueue: [String] = []
    private var cachedIdentifiers: [String] = []

    /// The top card and the two after it, for work that should be ready
    /// before a card shows (the clutter chip's scores).
    var upcomingIdentifiers: [String] {
        [currentIdentifier, nextIdentifier].compactMap { $0 } + identifierQueue.prefix(1)
    }

    // MARK: - Clutter Deck

    /// The search that fills the clutter deck while swiping (Part Q5); nil
    /// for every other deck. The search itself lives in `ClutterDeckSearch`.
    private(set) var clutterSearch: ClutterDeckSearch?

    /// The clutter deck's total keeps growing while its search runs.
    var isTotalGrowing: Bool {
        clutterSearch.map { !$0.isFinished } ?? false
    }

    /// The clutter deck has no card to show yet, but is still looking.
    var isWaitingForClutter: Bool {
        currentIdentifier == nil && isTotalGrowing
    }

    /// Found photos not swiped yet: the top card, the one behind it and the queue.
    private var waitingCount: Int {
        (currentIdentifier == nil ? 0 : 1) + (nextIdentifier == nil ? 0 : 1) + identifierQueue.count
    }

    // MARK: - Album Sync

    /// Carries each sort and its undo over to the iPhone albums.
    private let albumSync: SortAlbumSync

    /// The real iPhone album that photos are moved out of — nil when sorting
    /// copies, or when the source is a virtual album with nothing to remove from.
    private static func moveSourceAlbum(_ albumIdentifier: String?, sortMode: SortMode) -> String? {
        guard sortMode == .move,
              let albumIdentifier,
              !PhoneAlbum.isVirtual(albumIdentifier) else { return nil }
        return albumIdentifier
    }

    // MARK: - Undo

    private(set) var actionHistory: [SwipeAction] = []
    var canUndo: Bool { !actionHistory.isEmpty }

    // MARK: - Cached Counts

    /// Cached count of dismissed photos — updated only on dismiss/undo/delete, not every frame.
    private(set) var dismissedCount: Int = 0

    // MARK: - Init

    init(
        photoService: PhotoLibraryService,
        modelContext: ModelContext,
        startDate: Date,
        albumIdentifier: String? = nil,
        sortMode: SortMode = .copy,
        isOnThisDay: Bool = false
    ) {
        self.photoService = photoService
        self.modelContext = modelContext
        self.startDate = startDate
        self.albumIdentifier = albumIdentifier
        self.isOnThisDay = isOnThisDay
        self.albumSync = SortAlbumSync(
            photoService: photoService,
            modelContext: modelContext,
            sourceAlbum: Self.moveSourceAlbum(albumIdentifier, sortMode: sortMode)
        )
        self.dismissedCount = Self.fetchDismissedCount(modelContext: modelContext)
    }

    private static func fetchDismissedCount(modelContext: ModelContext) -> Int {
        do {
            return try modelContext.fetchCount(FetchDescriptor<DismissedPhoto>())
        } catch {
            print("culla: Couldn't count the trash: \(error)")
            return 0
        }
    }

    // MARK: - Initial Load

    @MainActor
    func loadInitialBatch() async {
        guard !isLoading, identifierQueue.isEmpty, currentIdentifier == nil else { return }
        isLoading = true
        actionHistory.removeAll()

        let excludedIDs = fetchExcludedIdentifiers()
        if albumIdentifier == PhoneAlbum.clutterIdentifier {
            await startClutterSearch(excluding: excludedIDs)
            return
        }

        let service = photoService
        let onThisDay = isOnThisDay
        let start = startDate
        let album = albumIdentifier
        // "From the very first photo" uses no album membership filter — same as culling all photos.
        let effectiveAlbum = album == PhoneAlbum.unsortedIdentifier ? nil : album

        // Walking a big library takes a moment, so do it in the background:
        // the screen keeps showing "Loading photos..." instead of freezing.
        let fetched = await Task.detached(priority: .userInitiated) { () -> [String] in
            if onThisDay {
                return service.fetchOnThisDayIdentifiers(excluding: excludedIDs, inAlbum: album)
            }
            return service.fetchAssetIdentifiers(from: start, excluding: excludedIDs, inAlbum: effectiveAlbum)
        }.value

        totalCount = fetched.count

        guard !fetched.isEmpty else {
            isEmpty = true
            isLoading = false
            return
        }

        // First photo is the top card, second waits behind it, the rest queue up.
        var queue = fetched
        let first = queue.removeFirst()
        currentIdentifier = first
        showDetails(photoService.assetInfo(for: first))

        if !queue.isEmpty {
            nextIdentifier = queue.removeFirst()
        }
        identifierQueue = queue

        // Preload upcoming photos
        let screenSize = UIScreen.main.bounds.size
        let targetSize = CGSize(width: screenSize.width * 2, height: screenSize.height * 2)
        cachedIdentifiers = Array(identifierQueue.prefix(3))
        photoService.startCaching(identifiers: cachedIdentifiers, targetSize: targetSize)

        isLoading = false
    }

    // MARK: - Swipe Actions

    /// Swipe left: dismiss current photo.
    @MainActor
    func dismissCurrent() {
        guard let identifier = currentIdentifier else { return }

        let dismissed = DismissedPhoto(assetIdentifier: identifier)
        modelContext.insert(dismissed)
        modelContext.saveOrLog("a dismissed photo")

        actionHistory.append(.dismissed(assetIdentifier: identifier, record: dismissed))
        #if DEBUG
        PhotoQualitySpike.shared.record(.dismissed, for: identifier)
        GallerySuggestionSpike.shared.record(.dismissed, for: identifier)
        #endif
        dismissedCount += 1
        sessionDismissedCount += 1
        advance()
    }

    /// Double-tap: skip photo without dismissing — it will reappear next session.
    @MainActor
    func skipCurrent() {
        guard let identifier = currentIdentifier else { return }
        actionHistory.append(.skipped(assetIdentifier: identifier))
        #if DEBUG
        PhotoQualitySpike.shared.record(.skipped, for: identifier)
        GallerySuggestionSpike.shared.record(.skipped, for: identifier)
        #endif
        advance()
    }

    /// Called when user sorts a photo into a gallery. Returns what changed,
    /// so the screen can say "Already in …" when the photo was there before
    /// (nil when there was no photo to sort).
    @MainActor
    @discardableResult
    func assignToGallery(_ gallery: Gallery) -> SortChange? {
        guard let identifier = currentIdentifier else { return nil }

        let change = recordSort(of: identifier, into: gallery)
        // Reaches the iPhone albums in the background, without holding the next card.
        let albumWork = albumSync.sort(identifier, into: gallery, isNew: change.isNew)

        actionHistory.append(.sorted(assetIdentifier: identifier, change: change, albumWork: albumWork))
        #if DEBUG
        PhotoQualitySpike.shared.record(.sorted, for: identifier)
        GallerySuggestionSpike.shared.record(.sorted(gallery.id), for: identifier)
        #endif
        sessionSortedCount += 1
        sessionGalleries.insert(gallery.id)
        advance()
        return change
    }

    /// Saves that `identifier` belongs to `gallery`. This Day and imported photos can
    /// show a photo that is already in that gallery: then no second record is made
    /// (it would show twice, and undoing it would take the photo out of the album).
    @MainActor
    private func recordSort(of identifier: String, into gallery: Gallery) -> SortChange {
        let existing = gallery.sortedPhotos.filter { $0.assetIdentifier == identifier }

        if existing.contains(where: { !$0.isImported }) {
            return .unchanged
        }

        if let imported = existing.first {
            // It came in with an album import; from now on it counts as sorted by the user.
            let previousSortedAt = imported.sortedAt
            imported.isImported = false
            imported.sortedAt = .now
            modelContext.saveOrLog("a sort")
            return .confirmedImport(imported, previousSortedAt: previousSortedAt)
        }

        let sorted = SortedPhoto(assetIdentifier: identifier, gallery: gallery)
        modelContext.insert(sorted)
        modelContext.saveOrLog("a sort")
        return .added(sorted)
    }

    // MARK: - Undo

    @MainActor
    func undo() {
        guard let action = actionHistory.last else { return }
        actionHistory.removeLast()

        switch action {
        case .dismissed(let identifier, let record):
            modelContext.delete(record)
            modelContext.saveOrLog("an undone dismissal")
            dismissedCount = max(dismissedCount - 1, 0)
            sessionDismissedCount = max(sessionDismissedCount - 1, 0)
            pushBackToFront(identifier: identifier)

        case .sorted(let identifier, let change, let albumWork):
            switch change {
            case .added(let record):
                modelContext.delete(record)
                modelContext.saveOrLog("a sort")
            case .confirmedImport(let record, let previousSortedAt):
                record.isImported = true
                record.sortedAt = previousSortedAt
                modelContext.saveOrLog("a sort")
            case .unchanged:
                break
            }
            sessionSortedCount = max(sessionSortedCount - 1, 0)
            pushBackToFront(identifier: identifier)
            albumSync.undo(identifier, albumWork)

        case .skipped(let identifier):
            pushBackToFront(identifier: identifier)
        }
    }

    // MARK: - Batch Delete

    /// Deletes all dismissed photos from the iPhone library.
    /// Nothing is deleted if the user denied it or there was nothing to delete.
    @MainActor
    func batchDeleteDismissed() async -> PhotoLibraryService.DeletionResult {
        let dismissed = modelContext.fetchOrLog(FetchDescriptor<DismissedPhoto>(), "the trash")
        guard !dismissed.isEmpty else { return .init() }

        let identifiers = dismissed.map(\.assetIdentifier)
        let result = await photoService.deletePhotos(identifiers: identifiers)

        // Only clean up records if the deletion actually happened
        if result.deletedCount > 0 {
            for record in dismissed where !result.refused.contains(record.assetIdentifier) {
                modelContext.delete(record)
            }
            modelContext.saveOrLog("the trash after deleting")
            // Counted again, not set to 0: more photos may have been
            // dismissed while iOS was getting ready to ask.
            dismissedCount = Self.fetchDismissedCount(modelContext: modelContext)
            forgetDismissals(of: Set(identifiers).subtracting(result.refused))
        }

        return result
    }

    /// Takes photos out of the trash: the ones iOS doesn't let Culla delete.
    func recoverDismissed(_ identifiers: Set<String>) {
        DismissedPhoto.recover(identifiers, in: modelContext)
        dismissedCount = Self.fetchDismissedCount(modelContext: modelContext)
        forgetDismissals(of: identifiers)
    }

    /// Deleted photos can't come back, so Undo must skip them. Otherwise it
    /// brought back an empty card and still counted them in "Undo (N)".
    private func forgetDismissals(of deleted: Set<String>) {
        actionHistory.removeAll { action in
            guard case .dismissed(let identifier, _) = action else { return false }
            return deleted.contains(identifier)
        }
    }

    // MARK: - Private

    @MainActor
    private func advance() {
        // One fewer found photo is waiting: the clutter search may go on.
        defer { clutterSearch?.resume() }
        processedCount += 1
        let passedDate = currentPhotoDate
        currentIdentifier = nextIdentifier

        if let current = currentIdentifier {
            showDetails(photoService.assetInfo(for: current))
        } else {
            showDetails(nil)
        }
        // After the last card, the place is right behind it.
        rememberPlace(currentPhotoDate ?? passedDate?.addingTimeInterval(0.001))

        if identifierQueue.isEmpty {
            nextIdentifier = nil
            // A clutter deck that's still searching isn't empty: it waits.
            if currentIdentifier == nil && !isTotalGrowing {
                isEmpty = true
            }
            return
        }

        nextIdentifier = identifierQueue.removeFirst()
        refreshCacheWindow()
    }

    /// Preloads the next three queued photos and lets go of the ones before.
    private func refreshCacheWindow() {
        let screenSize = UIScreen.main.bounds.size
        let targetSize = CGSize(width: screenSize.width * 2, height: screenSize.height * 2)
        let newWindow = Array(identifierQueue.prefix(3))
        let stale = cachedIdentifiers.filter { !newWindow.contains($0) }
        if !stale.isEmpty {
            photoService.stopCaching(identifiers: stale, targetSize: targetSize)
        }
        cachedIdentifiers = newWindow
        photoService.startCaching(identifiers: newWindow, targetSize: targetSize)
    }

    // MARK: - Clutter Search

    /// Opens the clutter deck: lists the photos from the start date, then
    /// lets the search add cards while the user swipes.
    @MainActor
    private func startClutterSearch(excluding excludedIDs: Set<String>) async {
        let service = photoService
        let start = startDate
        let candidates = await Task.detached(priority: .userInitiated) {
            service.clutterCandidates(from: start, excluding: excludedIDs)
        }.value

        let search = ClutterDeckSearch(
            candidates: candidates,
            wantsMore: { [weak self] in
                guard let self else { return false }
                return self.waitingCount < ClutterDeckSearch.lookahead
            },
            onFound: { [weak self] identifier in self?.appendFound(identifier) },
            onFinished: { [weak self] in self?.clutterSearchFinished() }
        )
        clutterSearch = search
        isLoading = false
        if search.isFinished {
            isEmpty = true
            return
        }
        search.resume()
    }

    /// Adds a photo the clutter search just found to the end of the deck.
    @MainActor
    private func appendFound(_ identifier: String) {
        totalCount += 1
        if currentIdentifier == nil {
            currentIdentifier = identifier
            showDetails(photoService.assetInfo(for: identifier))
            isEmpty = false
        } else if nextIdentifier == nil {
            nextIdentifier = identifier
        } else {
            identifierQueue.append(identifier)
            // Only the first three queued photos are preloaded.
            if identifierQueue.count <= 3 {
                refreshCacheWindow()
            }
        }
    }

    private func clutterSearchFinished() {
        if currentIdentifier == nil {
            isEmpty = true
        }
    }

    /// Stops the clutter search for good. Called when the deck closes.
    func stopClutterSearch() {
        clutterSearch?.cancel()
    }

    private func pushBackToFront(identifier: String) {
        // Deleted in the Photos app meanwhile: there is no photo to bring back.
        guard let info = photoService.assetInfo(for: identifier) else { return }
        #if DEBUG
        PhotoQualitySpike.shared.undo(identifier)
        GallerySuggestionSpike.shared.undo(identifier)
        #endif
        processedCount = max(processedCount - 1, 0)
        // Move next → back to queue front, current → next, restored → current
        if let next = nextIdentifier {
            identifierQueue.insert(next, at: 0)
        }
        nextIdentifier = currentIdentifier
        currentIdentifier = identifier
        showDetails(info)
        rememberPlace(currentPhotoDate)
        isEmpty = false
    }

    /// Home offers to go on from here next time. This Day has no place to go
    /// back to, and just opening a deck doesn't move it: only swiping does.
    private func rememberPlace(_ date: Date?) {
        guard !isOnThisDay, let date else { return }
        StartPointMemory.remember(place: date, inAlbum: albumIdentifier)
    }

    /// What the screen and VoiceOver say about the photo on top.
    private func showDetails(_ info: PhotoLibraryService.AssetInfo?) {
        currentPhotoDate = info?.creationDate
        currentPhotoIsFavorite = info?.isFavorite ?? false
        currentVideoDuration = info.flatMap { $0.isVideo ? $0.duration : nil }
    }

    private func fetchExcludedIdentifiers() -> Set<String> {
        // Dismissed photos are always left out: they're waiting in the trash.
        // Sorted photos (non-imports) are left out too, except in This Day, which
        // revisits every photo from this date, sorted or not.
        // Imported photos always appear so the user can move/copy them to other galleries.
        var excluded = Set<String>()

        if !isOnThisDay {
            let sortedDescriptor = FetchDescriptor<SortedPhoto>(
                predicate: #Predicate<SortedPhoto> { !$0.isImported }
            )
            let sorted = modelContext.fetchOrLog(sortedDescriptor, "the sorted photos")
            excluded.formUnion(sorted.map(\.assetIdentifier))
        }

        let dismissed = modelContext.fetchOrLog(FetchDescriptor<DismissedPhoto>(), "the trash")
        excluded.formUnion(dismissed.map(\.assetIdentifier))

        return excluded
    }
}

// MARK: - Supporting Types

enum SwipeAction {
    case dismissed(assetIdentifier: String, record: DismissedPhoto)
    case sorted(assetIdentifier: String, change: SortChange, albumWork: SortAlbumWork)
    case skipped(assetIdentifier: String)
}

/// What sorting a photo changed, so undo reverses exactly that.
enum SortChange {
    /// A new record was saved and the photo added to the gallery's album.
    case added(SortedPhoto)
    /// The photo was in the gallery as an import; it now counts as sorted by the user.
    case confirmedImport(SortedPhoto, previousSortedAt: Date)
    /// The photo was already sorted into this gallery: nothing changed.
    case unchanged

    /// The gallery didn't have the photo before.
    var isNew: Bool {
        if case .added = self { return true }
        return false
    }
}

/// When sorting from an existing album, determines whether photos
/// are moved out of the source album or kept in both.
enum SortMode {
    case move   // remove from source album after sorting
    case copy   // keep in source album too
}
