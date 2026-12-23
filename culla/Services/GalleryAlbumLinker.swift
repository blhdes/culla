import Foundation
import Photos
import SwiftData

/// Gives each gallery its iPhone album. The only place that links the two, so
/// two galleries never end up sharing one album.
///
/// Requests run one after another: creating a gallery and sorting into it right
/// away both ask for its album, and together they could make two.
final class GalleryAlbumLinker {

    static let shared = GalleryAlbumLinker()

    private let photoService = PhotoLibraryService.shared
    private var lastRequest: Task<String?, Never>?

    private init() {}

    /// The gallery's album, created if it has none, and made again if it was
    /// deleted in the Photos app. Nil when there's no album to write to.
    ///
    /// `newPhoto` is the photo being sorted right now. The caller adds it to the
    /// album itself, so it can tell what its own sort changed.
    @discardableResult
    func albumIdentifier(
        for gallery: Gallery,
        in context: ModelContext,
        newPhoto: String? = nil
    ) async -> String? {
        let previous = lastRequest
        let request = Task {
            _ = await previous?.value
            return await link(gallery, in: context, newPhoto: newPhoto)
        }
        lastRequest = request
        return await request.value
    }

    private func link(_ gallery: Gallery, in context: ModelContext, newPhoto: String?) async -> String? {
        // Deleted while this request waited its turn.
        guard gallery.modelContext != nil else { return nil }

        let oldAlbumID = gallery.albumIdentifier
        if let oldAlbumID {
            if PhotoLibraryService.album(withIdentifier: oldAlbumID) != nil { return oldAlbumID }
            // Limited access hides albums that still exist: don't make a second one.
            guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized else {
                print("culla: Can't see the gallery's album with limited access")
                return nil
            }
        }

        let takenAlbumIDs: Set<String>
        do {
            takenAlbumIDs = Set(try context.fetch(FetchDescriptor<Gallery>()).compactMap(\.albumIdentifier))
        } catch {
            print("culla: Failed to read which albums are taken: \(error)")
            return nil
        }

        guard let albumID = await photoService.createAlbum(
            name: gallery.name, takenAlbumIDs: takenAlbumIDs
        ) else { return nil }

        // Deleted while Photos was creating the album.
        guard gallery.modelContext != nil else { return nil }
        gallery.albumIdentifier = albumID
        do {
            try context.save()
        } catch {
            print("culla: Failed to save the gallery's album: \(error)")
        }

        // The album was deleted in Photos and made again: put back the photos
        // sorted here by hand, so it matches what the gallery shows.
        if oldAlbumID != nil {
            let sortedByHand = gallery.sortedPhotos
                .filter { !$0.isImported && $0.assetIdentifier != newPhoto }
                .map(\.assetIdentifier)
            await photoService.addPhotos(assetIdentifiers: sortedByHand, toAlbum: albumID)
        }
        return albumID
    }
}
