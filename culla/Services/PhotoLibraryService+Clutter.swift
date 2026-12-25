import Photos

extension PhotoLibraryService {

    // MARK: - Clutter Deck

    /// The photos the clutter deck may show, oldest first from `startDate`:
    /// every still image not yet sorted or dismissed. Screenshots stay out: they
    /// read well, and they have their own iPhone album in the list. Videos never
    /// count as clutter, so the "Include videos" setting doesn't apply here.
    nonisolated func clutterCandidates(
        from startDate: Date,
        excluding excludedIDs: Set<String>
    ) -> [String] {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "mediaType == %d AND creationDate >= %@",
            PHAssetMediaType.image.rawValue, startDate as NSDate
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let result = PHAsset.fetchAssets(with: options)

        var candidates: [String] = []
        candidates.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            guard !asset.mediaSubtypes.contains(.photoScreenshot),
                  !excludedIDs.contains(asset.localIdentifier) else { return }
            candidates.append(asset.localIdentifier)
        }
        return candidates
    }
}
