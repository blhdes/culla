import SwiftUI
import SwiftData

@Observable
final class GalleryViewModel {
    var galleries: [Gallery] = []
    /// The last "Delete Gallery & Photos" left photos iOS wouldn't delete.
    var hasUndeletablePhotos = false

    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        fetchGalleries()
    }

    // MARK: - Fetch

    func fetchGalleries() {
        let descriptor = FetchDescriptor<Gallery>(sortBy: [SortDescriptor(\.displayOrder)])
        galleries = (try? modelContext.fetch(descriptor)) ?? []
    }

    // MARK: - Create

    func createGallery(name: String, iconName: String = "folder.fill", colorHex: String? = nil) {
        // Other screens add galleries too (album import, the Manage sheet),
        // so refresh first — a stale count would hand the new gallery an
        // order number (and default colour) that's already taken.
        fetchGalleries()
        let gallery = Gallery(
            name: name,
            iconName: iconName,
            colorHex: colorHex,
            displayOrder: galleries.count
        )
        modelContext.insert(gallery)
        save()
        fetchGalleries()

        // Create matching iPhone Photos album
        Task { await GalleryAlbumLinker.shared.albumIdentifier(for: gallery, in: modelContext) }
    }

    // MARK: - Rename

    /// The names as they are now, to tell later which ones were edited.
    func currentNames() -> [UUID: String] {
        fetchGalleries()
        return Dictionary(uniqueKeysWithValues: galleries.map { ($0.id, $0.name) })
    }

    /// Saves the names edited in the list and gives the changed ones to the
    /// iPhone albums too. A name left empty goes back to what it was.
    func saveNames(editedFrom oldNames: [UUID: String]) {
        fetchGalleries()
        for gallery in galleries {
            let oldName = oldNames[gallery.id]
            let edited = gallery.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = edited.isEmpty ? (oldName ?? String(localized: "Untitled")) : edited
            if gallery.name != name { gallery.name = name }

            guard name != oldName, let albumID = gallery.albumIdentifier else { continue }
            Task { await PhotoLibraryService.shared.renameAlbum(identifier: albumID, to: name) }
        }
        save()
    }

    // MARK: - Delete

    /// Unlinks the gallery from Culla only. iPhone album and photos stay untouched.
    /// The gallery can be re-imported later via "Import from Phone."
    func unlinkGallery(_ gallery: Gallery) {
        gallery.deleteWithRecords(from: modelContext)
        save()
        fetchGalleries()
        renumberDisplayOrder()
    }

    /// Removes the gallery from Culla AND deletes the iPhone album.
    /// Photos stay in the library but lose their album grouping.
    func deleteGallery(_ gallery: Gallery) {
        let albumID = gallery.albumIdentifier
        gallery.deleteWithRecords(from: modelContext)
        save()
        fetchGalleries()
        renumberDisplayOrder()
        deleteAlbumIfUnused(albumID)
    }

    /// Permanently deletes the gallery's photos (see `photosToDelete`), then removes the gallery
    /// and its iPhone album.
    /// Returns `false` — and changes nothing — when the user cancels the iOS prompt.
    @discardableResult
    func deleteGalleryAndPhotos(_ gallery: Gallery) async -> Bool {
        let identifiers = await photosToDelete(in: gallery)
        // Removed some other way while its album was being read.
        guard gallery.modelContext != nil else { return false }
        let service = PhotoLibraryService.shared

        if !identifiers.isEmpty {
            let result = await service.deletePhotos(identifiers: identifiers)
            hasUndeletablePhotos = !result.refused.isEmpty
            let deleted = result.deletedCount
            // Nothing deleted while the photos still exist = "Don't Allow" (or iOS failed).
            // Leave the gallery and its album exactly as they were.
            if deleted == 0 && service.existingPhotoCount(identifiers: identifiers) > 0 {
                return false
            }
            // Recorded here so both entry points — the gallery list and the
            // gallery screen — update Insights the same way.
            if deleted > 0 {
                let defaults = UserDefaults.standard
                defaults.set(
                    defaults.integer(forKey: "totalDeletedPhotos") + deleted,
                    forKey: "totalDeletedPhotos"
                )
                DailyStats.upsert(in: modelContext, deletedDelta: deleted)
            }
        }

        let albumID = gallery.albumIdentifier
        gallery.deleteWithRecords(from: modelContext)
        save()
        fetchGalleries()
        renumberDisplayOrder()

        deleteAlbumIfUnused(albumID)
        return true
    }

    // MARK: - Private

    /// The photos that "Delete Gallery & Photos" may delete: the ones Culla lists that are
    /// still in the gallery's album. Culla's list can be out of date (a photo taken out of the
    /// album in Photos stays on it), and a photo deleted by mistake is far worse than one left.
    ///
    /// Without an album of its own to check against (deleted in Photos, hidden by limited
    /// access, or shared with another gallery), only photos sorted here by hand count.
    private func photosToDelete(in gallery: Gallery) async -> [String] {
        let listed = Set(gallery.sortedPhotos.map(\.assetIdentifier))
        let sortedByHand = Set(gallery.sortedPhotos.filter { !$0.isImported }.map(\.assetIdentifier))
        guard let albumID = gallery.albumIdentifier else { return Array(sortedByHand) }

        fetchGalleries()
        let isShared = galleries.contains { $0.albumIdentifier == albumID && $0.id != gallery.id }

        // Off the main thread: a big album takes a moment to read.
        let inAlbum = await Task.detached(priority: .userInitiated) {
            PhotoLibraryService.allIdentifiers(inAlbum: albumID)
        }.value
        guard let inAlbum else { return Array(sortedByHand) }
        return Array((isShared ? sortedByHand : listed).intersection(inAlbum))
    }

    /// Deletes a removed gallery's iPhone album, unless another gallery uses it
    /// too (up to 3.5.0, two galleries with the same name shared one album).
    /// Not awaited, so callers can leave the gallery screen right away.
    private func deleteAlbumIfUnused(_ albumID: String?) {
        guard let albumID, !galleries.contains(where: { $0.albumIdentifier == albumID }) else { return }
        Task { await PhotoLibraryService.shared.deleteAlbum(identifier: albumID) }
    }

    private func renumberDisplayOrder() {
        for (index, gallery) in galleries.enumerated() {
            gallery.displayOrder = index
        }
        save()
    }

    private func save() {
        do {
            try modelContext.save()
        } catch {
            print("culla: Failed to save the galleries: \(error)")
        }
    }
}
