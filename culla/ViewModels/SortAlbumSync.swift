import Foundation
import SwiftData

/// Carries the swipe deck's sorts, and their undos, over to the iPhone albums.
///
/// One at a time and in the order the user made them, even when undo is tapped
/// before the sort has reached Photos. Leaving the app right after a sort
/// doesn't cut it short: iOS gives it time to finish.
final class SortAlbumSync {

    private let photoService: PhotoLibraryService
    private let modelContext: ModelContext
    /// The real iPhone album photos are moved out of. Nil when sorting copies.
    private let sourceAlbum: String?
    private var lastWrite: Task<Void, Never>?
    private var pendingWrites = 0
    private let extraTime = ExtraBackgroundTime("Sort into albums")

    init(photoService: PhotoLibraryService, modelContext: ModelContext, sourceAlbum: String?) {
        self.photoService = photoService
        self.modelContext = modelContext
        self.sourceAlbum = sourceAlbum
    }

    /// Puts a sorted photo into its gallery's album and, when moving, takes it
    /// out of the source album. The photo only leaves the source once it's safe
    /// in the other album, so a failed write can't leave it without any.
    ///
    /// `isNew` is false when the gallery already had the photo. Then there's
    /// only work to do if it's being moved.
    func sort(_ identifier: String, into gallery: Gallery, isNew: Bool) -> SortAlbumWork {
        let work = SortAlbumWork()
        guard isNew || sourceAlbum != nil else { return work }

        enqueue { [self] in
            guard let album = await GalleryAlbumLinker.shared.albumIdentifier(
                for: gallery, in: modelContext, newPhoto: identifier
            ) else {
                print("culla: No album to sort into, the photo stays where it was")
                return
            }

            switch await photoService.addPhoto(assetIdentifier: identifier, toAlbum: album) {
            case .added: work.addedTo = album
            case .alreadyThere: break
            case .failed: return
            }

            // Dropped on the gallery it comes from: it's already in the right place.
            guard let sourceAlbum, sourceAlbum != album else { return }
            await takeOut(identifier, of: sourceAlbum, work: work)
        }
        return work
    }

    /// Puts back exactly what `sort` changed.
    func undo(_ identifier: String, _ work: SortAlbumWork) {
        // `work` is read inside, once the sort itself has finished.
        enqueue { [self] in
            if let source = work.takenOutOf {
                let result = await photoService.addPhoto(assetIdentifier: identifier, toAlbum: source)
                guard result != .failed else {
                    print("culla: Couldn't put the photo back, it stays in the gallery's album")
                    return
                }
                restoreSourceRecords(of: identifier, work: work)
            }
            if let album = work.addedTo {
                await photoService.removePhoto(assetIdentifier: identifier, fromAlbum: album)
            }
        }
    }

    // MARK: - Source Gallery

    /// Takes the photo out of the source album, and out of any gallery linked to
    /// it. A gallery that kept listing it would still count the photo as its own.
    private func takeOut(_ identifier: String, of album: String, work: SortAlbumWork) async {
        guard await photoService.removePhoto(assetIdentifier: identifier, fromAlbum: album) else { return }
        work.takenOutOf = album

        do {
            for record in try records(of: identifier) {
                guard let gallery = record.gallery, gallery.albumIdentifier == album else { continue }
                work.removedRecords.append(
                    .init(gallery: gallery, sortedAt: record.sortedAt, isImported: record.isImported)
                )
                modelContext.delete(record)
            }
            if !work.removedRecords.isEmpty { try modelContext.save() }
        } catch {
            print("culla: Failed to take a moved photo off its old gallery: \(error)")
        }
    }

    private func restoreSourceRecords(of identifier: String, work: SortAlbumWork) {
        do {
            let current = try records(of: identifier)
            for old in work.removedRecords {
                // The gallery may be gone by now, or may have found the photo
                // in its album again by itself.
                guard old.gallery.modelContext != nil,
                      !current.contains(where: { $0.gallery?.id == old.gallery.id }) else { continue }
                let record = SortedPhoto(
                    assetIdentifier: identifier, gallery: old.gallery, isImported: old.isImported
                )
                record.sortedAt = old.sortedAt
                modelContext.insert(record)
            }
            if !work.removedRecords.isEmpty { try modelContext.save() }
        } catch {
            print("culla: Failed to give a photo back to its old gallery: \(error)")
        }
    }

    private func records(of identifier: String) throws -> [SortedPhoto] {
        try modelContext.fetch(FetchDescriptor<SortedPhoto>(
            predicate: #Predicate { $0.assetIdentifier == identifier }
        ))
    }

    // MARK: - Queue

    /// Queues a write behind any write still in flight.
    private func enqueue(_ write: @escaping @MainActor () async -> Void) {
        let previous = lastWrite
        pendingWrites += 1
        extraTime.begin()
        lastWrite = Task {
            await previous?.value
            await write()
            pendingWrites -= 1
            if pendingWrites == 0 { extraTime.end() }
        }
    }
}

/// What one sort changed in the iPhone albums, so undo puts back exactly that.
/// Filled in while the sort reaches Photos, a moment after the card has gone.
final class SortAlbumWork {
    /// The gallery's album, if the sort put the photo there (nil if it already was).
    var addedTo: String?
    /// The album a move took the photo out of.
    var takenOutOf: String?
    /// The records that listed the photo in galleries linked to that album.
    var removedRecords: [RemovedRecord] = []

    struct RemovedRecord {
        let gallery: Gallery
        let sortedAt: Date
        let isImported: Bool
    }
}
