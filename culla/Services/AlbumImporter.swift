import Foundation
import SwiftData

/// One iPhone album the user picked, reduced to what the importer needs.
/// A plain value, so it can be handed to the background importer safely.
nonisolated struct AlbumImportRequest: Sendable {
    let name: String
    let albumIdentifier: String
    /// The count shown in the picker. Only used to size the progress bar
    /// before the real list of photos has been read.
    let estimatedPhotoCount: Int
}

/// How far an import has got. Sent to the screen while the import runs.
nonisolated struct AlbumImportProgress: Sendable, Equatable {
    var albumName: String = ""
    /// Position of the album being imported, starting at 0.
    var albumIndex: Int = 0
    var albumCount: Int
    var photosDone: Int = 0
    var photosTotal: Int
    /// Photos added so far for the album being imported, out of its own total.
    var albumPhotosDone: Int = 0
    var albumPhotosTotal: Int = 0
    /// How many albums are fully saved. Album `i` is done when `i < albumsFinished`.
    var albumsFinished: Int = 0

    /// 0…1 for the whole import, for progress bars and rings.
    var fraction: Double {
        guard photosTotal > 0 else { return 0 }
        return min(1, Double(photosDone) / Double(photosTotal))
    }

    /// 0…1 for the album being imported.
    var albumFraction: Double {
        guard albumPhotosTotal > 0 else { return 0 }
        return min(1, Double(albumPhotosDone) / Double(albumPhotosTotal))
    }
}

/// Thrown when an album can't be saved. Albums saved before it stay
/// imported, so their gallery IDs travel with the error.
nonisolated struct AlbumImportFailure: Error {
    let albumName: String
    let importedGalleryIDs: [UUID]
    let underlying: any Error

    /// True when the import was cancelled (iOS stopped the background task,
    /// or he stopped it from iOS's progress UI), not a save error.
    var wasStopped: Bool { underlying is CancellationError }
}

/// Creates galleries from iPhone albums on its own database context, away
/// from the main thread, so a big first import never freezes the screen.
///
/// Create it and call it inside `Task.detached`: a model actor made or called
/// from the main thread does its work there too, which would bring the freeze back.
@ModelActor
actor AlbumImporter {
    /// How many photo records to add between two progress updates. Small
    /// enough for a smooth bar, big enough not to flood the main thread.
    private static let progressStep = 250

    /// Imports each album as a gallery and returns the new gallery IDs.
    ///
    /// Each album is saved as soon as it's done, so if the app closes
    /// mid-import, the albums already saved stay whole. Cancelling the task
    /// stops it at the next progress step and drops only the album in progress.
    ///
    /// Not `async` on purpose. After an `await` on the main actor, SwiftData's
    /// actor goes on working on the main thread. So progress goes out through
    /// `report`, which nobody has to wait for. It's finished when this returns.
    func importAlbums(
        _ albums: [AlbumImportRequest],
        startingDisplayOrder: Int,
        from service: PhotoLibraryService,
        report: AsyncStream<AlbumImportProgress>.Continuation
    ) throws -> [UUID] {
        defer { report.finish() }
        // Records wait without a gallery until their album is complete, so
        // nothing may be saved before that.
        modelContext.autosaveEnabled = false
        var progress = AlbumImportProgress(
            albumCount: albums.count,
            photosTotal: albums.reduce(0) { $0 + $1.estimatedPhotoCount }
        )
        var newGalleryIDs: [UUID] = []
        let start = Date()

        for (index, album) in albums.enumerated() {
            try stopIfCancelled(album: album.name, savedIDs: newGalleryIDs, progress: progress, start: start)
            progress.albumName = album.name
            progress.albumIndex = index
            progress.albumPhotosDone = 0
            progress.albumPhotosTotal = album.estimatedPhotoCount
            report.yield(progress)

            let identifiers = service.fetchAssetIdentifiers(
                from: .distantPast,
                excluding: [],
                inAlbum: album.albumIdentifier
            )
            // The picker's count is only an estimate: swap it for the real one.
            progress.photosTotal += identifiers.count - album.estimatedPhotoCount
            progress.albumPhotosTotal = identifiers.count

            let gallery = Gallery(
                name: album.name,
                displayOrder: startingDisplayOrder + index,
                albumIdentifier: album.albumIdentifier
            )
            modelContext.insert(gallery)

            let photosDoneBefore = progress.photosDone
            var records: [SortedPhoto] = []
            records.reserveCapacity(identifiers.count)
            for (offset, identifier) in identifiers.enumerated() {
                let record = SortedPhoto(assetIdentifier: identifier, isImported: true)
                modelContext.insert(record)
                records.append(record)

                let inserted = offset + 1
                if inserted.isMultiple(of: Self.progressStep) {
                    progress.photosDone = photosDoneBefore + inserted
                    progress.albumPhotosDone = inserted
                    report.yield(progress)
                    try stopIfCancelled(album: album.name, savedIDs: newGalleryIDs, progress: progress, start: start)
                }
            }

            // All at once: one by one, 20,000 photos took close to a minute.
            gallery.link(records)

            do {
                try modelContext.save()
            } catch {
                // Drop this album's half-made records so nothing partial is
                // saved later by accident.
                modelContext.rollback()
                throw AlbumImportFailure(
                    albumName: album.name,
                    importedGalleryIDs: newGalleryIDs,
                    underlying: error
                )
            }

            newGalleryIDs.append(gallery.id)
            progress.photosDone = photosDoneBefore + identifiers.count
            progress.albumPhotosDone = identifiers.count
            progress.albumsFinished = index + 1
            report.yield(progress)
        }

        print("[import] \(albums.count) albums, \(progress.photosDone) photos in \(Self.timing(progress.photosDone, since: start))")
        return newGalleryIDs
    }

    /// Throws when the task was cancelled, after dropping the unsaved records
    /// of the album in progress. Albums saved before it stay imported.
    private func stopIfCancelled(album: String, savedIDs: [UUID], progress: AlbumImportProgress, start: Date) throws {
        guard Task.isCancelled else { return }
        modelContext.rollback()
        print("[import] stopped at \"\(album)\" after \(progress.albumsFinished) of \(progress.albumCount) albums, \(progress.photosDone) photos in \(Self.timing(progress.photosDone, since: start))")
        throw AlbumImportFailure(albumName: album, importedGalleryIDs: savedIDs, underlying: CancellationError())
    }

    /// "4.21 s (1624 photos/s)". The rate sets `AlbumImportBackgroundTask.minimumPhotos`.
    private static func timing(_ photos: Int, since start: Date) -> String {
        let seconds = Date().timeIntervalSince(start)
        let rate = seconds > 0 ? Int(Double(photos) / seconds) : 0
        return String(format: "%.2f s (%d photos/s)", seconds, rate)
    }
}
