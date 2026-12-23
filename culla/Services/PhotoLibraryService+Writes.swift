import os
import Photos

extension PhotoLibraryService {

    // MARK: - Favorite Toggle

    /// Toggles the favorite state of a photo. Returns the new state (true = now favorited).
    func toggleFavorite(identifier: String) async -> Bool {
        guard let asset = PHAsset.fetchAssets(
            withLocalIdentifiers: [identifier], options: nil
        ).firstObject else { return false }

        let newValue = !asset.isFavorite
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetChangeRequest(for: asset)
                request.isFavorite = newValue
            }
            invalidateCalendarDataCache()
            return newValue
        } catch {
            print("culla: Failed to toggle favorite: \(Self.describe(error))")
            return asset.isFavorite
        }
    }

    // MARK: - Album Write Operations

    /// Creates a new album in the iPhone Photos library. Returns its localIdentifier.
    /// If the user already has an album with that name, returns that one instead,
    /// unless it belongs to another gallery (`takenAlbumIDs`) or iOS doesn't let
    /// apps add photos to it (shared albums, albums synced from a computer).
    ///
    /// Call it through `GalleryAlbumLinker`, which knows which albums are taken.
    func createAlbum(name: String, takenAlbumIDs: Set<String>) async -> String? {
        let fetchOptions = PHFetchOptions()
        fetchOptions.predicate = NSPredicate(format: "title == %@", name)
        var reusableID: String?
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: fetchOptions)
            .enumerateObjects { album, _, stop in
                guard album.canPerform(.addContent),
                      !takenAlbumIDs.contains(album.localIdentifier) else { return }
                reusableID = album.localIdentifier
                stop.pointee = true
            }
        if let reusableID { return reusableID }

        // Take the new album's own identifier. Looking it up by name afterwards
        // could find another album with the same name.
        let newID = OSAllocatedUnfairLock<String?>(initialState: nil)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
                let identifier = request.placeholderForCreatedAssetCollection.localIdentifier
                newID.withLock { $0 = identifier }
            }
            return newID.withLock { $0 }
        } catch {
            print("culla: Failed to create album '\(name)': \(Self.describe(error))")
            return nil
        }
    }

    /// How adding a photo to an album went.
    enum AlbumAddResult {
        case added
        /// It was in the album before, so undo must leave it there.
        case alreadyThere
        case failed
    }

    /// Adds a photo to an iPhone Photos album.
    func addPhoto(assetIdentifier: String, toAlbum albumIdentifier: String) async -> AlbumAddResult {
        guard let asset = PHAsset.fetchAssets(
            withLocalIdentifiers: [assetIdentifier], options: nil
        ).firstObject,
              let album = Self.album(withIdentifier: albumIdentifier),
              album.canPerform(.addContent) else {
            print("culla: Can't add the photo: it or the album is gone, or the album is read-only")
            return .failed
        }

        var isAlreadyThere = false
        PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
            .enumerateObjects { collection, _, stop in
                guard collection.localIdentifier == albumIdentifier else { return }
                isAlreadyThere = true
                stop.pointee = true
            }
        if isAlreadyThere { return .alreadyThere }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                guard let request = PHAssetCollectionChangeRequest(for: album) else { return }
                request.addAssets([asset] as NSFastEnumeration)
            }
            invalidateCalendarDataCache()
            return .added
        } catch {
            print("culla: Failed to add photo to album: \(Self.describe(error))")
            return .failed
        }
    }

    /// Adds many photos to an iPhone Photos album in one go.
    func addPhotos(assetIdentifiers: [String], toAlbum albumIdentifier: String) async {
        guard !assetIdentifiers.isEmpty,
              let album = Self.album(withIdentifier: albumIdentifier) else { return }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: assetIdentifiers, options: nil)
        guard assets.count > 0 else { return }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                guard let request = PHAssetCollectionChangeRequest(for: album) else { return }
                request.addAssets(assets as NSFastEnumeration)
            }
            invalidateCalendarDataCache()
        } catch {
            print("culla: Failed to add \(assets.count) photos to album: \(Self.describe(error))")
        }
    }

    /// Removes a photo from an iPhone Photos album (does NOT delete the photo itself).
    /// Returns whether it was removed: iOS fills some albums itself (Screenshots,
    /// Selfies…) and doesn't let anyone take photos out of them.
    @discardableResult
    func removePhoto(assetIdentifier: String, fromAlbum albumIdentifier: String) async -> Bool {
        guard let asset = PHAsset.fetchAssets(
            withLocalIdentifiers: [assetIdentifier], options: nil
        ).firstObject,
              let album = Self.album(withIdentifier: albumIdentifier),
              album.canPerform(.removeContent) else {
            print("culla: Can't take the photo out: it or the album is gone, or the album is read-only")
            return false
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                guard let request = PHAssetCollectionChangeRequest(for: album) else { return }
                request.removeAssets([asset] as NSFastEnumeration)
            }
            invalidateCalendarDataCache()
            return true
        } catch {
            print("culla: Failed to remove photo from album: \(Self.describe(error))")
            return false
        }
    }

    /// Renames an iPhone Photos album.
    func renameAlbum(identifier: String, to newName: String) async {
        guard let album = PHAssetCollection.fetchAssetCollections(
            withLocalIdentifiers: [identifier], options: nil
        ).firstObject else { return }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                guard let request = PHAssetCollectionChangeRequest(for: album) else { return }
                request.title = newName
            }
        } catch {
            print("culla: Failed to rename album: \(Self.describe(error))")
        }
    }

    /// Deletes an iPhone Photos album (does NOT delete the photos inside it).
    func deleteAlbum(identifier: String) async {
        guard let album = PHAssetCollection.fetchAssetCollections(
            withLocalIdentifiers: [identifier], options: nil
        ).firstObject else { return }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCollectionChangeRequest.deleteAssetCollections(
                    [album] as NSFastEnumeration
                )
            }
        } catch {
            print("culla: Failed to delete album: \(Self.describe(error))")
        }
    }

    // MARK: - Photo Deletion

    /// Permanently deletes photos from the iPhone library. iOS shows one confirmation dialog.
    /// Returns the number of photos actually deleted.
    func deletePhotos(identifiers: [String]) async -> Int {
        guard !identifiers.isEmpty else { return 0 }

        // Same lookup as `existingIdentifiers`, so hidden photos get deleted too.
        // With the default lookup they were skipped, and a gallery made only of
        // hidden photos looked like a cancelled delete forever.
        let assets = PHAsset.fetchAssets(
            withLocalIdentifiers: identifiers, options: Self.lookupOptions()
        )
        guard assets.count > 0 else { return 0 }

        let count = assets.count
        // Measure freed space BEFORE deletion — the assets are gone afterwards.
        // Off the main thread: sizes are read one by one, which can hold the
        // screen up with a big trash. Callers must not let these photos be
        // recovered meanwhile (they check `isDeleting`).
        let (freedBytes, unknownSizes) = await Task.detached(priority: .userInitiated) {
            Self.totalByteSize(of: identifiers)
        }.value
        if unknownSizes > 0 {
            print("[storage] \(unknownSizes) of \(count) deleted photos had no known size; the Storage card undercounts them")
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets as NSFastEnumeration)
            }
            Self.recordReclaimed(bytes: freedBytes)
            invalidateCalendarDataCache()
            CalendarThumbnailCache.shared.evict(identifiers)
            return count
        } catch {
            print("culla: Failed to delete photos: \(Self.describe(error))")
            return 0
        }
    }

    // MARK: - Errors

    /// Error text for the console. Names Photos' "limit exceeded" error (new
    /// in iOS 26.1) so a hit stands out from ordinary failures.
    nonisolated static func describe(_ error: any Error) -> String {
        if #available(iOS 26.1, *), (error as? PHPhotosError)?.code == .limitExceeded {
            return "Photos limit exceeded (PHPhotosError.limitExceeded): \(error)"
        }
        return "\(error)"
    }

    // MARK: - Reclaimed storage tracking

    /// Accumulates freed bytes into the running total the Insights "Storage"
    /// card reads. Stored in UserDefaults so it survives relaunch, mirroring
    /// `totalDeletedPhotos`. The photo count itself comes from
    /// `totalDeletedPhotos`, so the two never desync.
    private static func recordReclaimed(bytes: Int64) {
        guard bytes > 0 else { return }
        let defaults = UserDefaults.standard
        defaults.set(defaults.double(forKey: "totalReclaimedBytes") + Double(bytes), forKey: "totalReclaimedBytes")
    }
}
