#if CULLA_SANDBOX
import CoreLocation
import Photos   // Only for Apple's plain lists of values. They touch nothing.
import UIKit

// The test app's own versions of Apple's Photos types, with the same names.
// Swift picks a type from the app over an imported one, so Culla's code talks
// to these without changing a line, and the test app ends up without a single
// call to the real Photos. Only the test app compiles this file. The images
// and videos are in `SandboxMedia.swift`.

// MARK: - Results and options

nonisolated final class PHFetchOptions: NSObject {
    var predicate: NSPredicate?
    var sortDescriptors: [NSSortDescriptor]?
    var fetchLimit = 0
    var includeHiddenAssets = false
    var includeAllBurstAssets = false
    var includeAssetSourceTypes: PHAssetSourceType = []
}

nonisolated final class PHFetchResult<ObjectType: AnyObject>: NSObject, NSFastEnumeration, @unchecked Sendable {
    private let items: NSArray
    init(_ items: [ObjectType]) { self.items = items as NSArray }
    var count: Int { items.count }
    var firstObject: ObjectType? { items.firstObject as? ObjectType }
    func object(at index: Int) -> ObjectType { items.object(at: index) as! ObjectType }
    func enumerateObjects(_ block: (ObjectType, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {
        var stop = ObjCBool(false)
        for index in 0..<items.count {
            block(object(at: index), index, &stop)
            if stop.boolValue { return }
        }
    }
    func countByEnumerating(with state: UnsafeMutablePointer<NSFastEnumerationState>, objects buffer: AutoreleasingUnsafeMutablePointer<AnyObject?>, count len: Int) -> Int {
        items.countByEnumerating(with: state, objects: buffer, count: len)
    }
}

nonisolated private func narrowed<T: NSObject>(_ found: [T], _ options: PHFetchOptions?) -> [T] {
    var found = found
    if let predicate = options?.predicate { found = found.filter { predicate.evaluate(with: $0) } }
    if let order = options?.sortDescriptors, !order.isEmpty {
        found = (found as NSArray).sortedArray(using: order) as! [T]
    }
    if let limit = options?.fetchLimit, limit > 0 { found = Array(found.prefix(limit)) }
    return found
}

// MARK: - Photos and albums

nonisolated final class PHAsset: NSObject, @unchecked Sendable {
    let photo: SandboxLibrary.Photo
    init(_ photo: SandboxLibrary.Photo) { self.photo = photo }

    @objc var localIdentifier: String { photo.id }
    @objc var creationDate: Date? { photo.date }
    @objc var modificationDate: Date? { photo.date }
    @objc var mediaType: PHAssetMediaType { photo.isVideo ? .video : .image }
    @objc var mediaSubtypes: PHAssetMediaSubtype { photo.isScreenshot ? .photoScreenshot : [] }
    @objc var isFavorite: Bool { photo.isFavorite }
    @objc var isHidden: Bool { photo.isHidden }
    var pixelWidth: Int { Int(photo.size.width) }
    var pixelHeight: Int { Int(photo.size.height) }
    var duration: TimeInterval { photo.duration }
    var location: CLLocation? { nil }
    func canPerform(_ operation: PHAssetEditOperation) -> Bool { operation != .delete || photo.canBeDeleted }

    private static func result(_ found: [SandboxLibrary.Photo], _ options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        let showsHidden = options?.includeHiddenAssets == true
        let visible = found.filter { showsHidden || !$0.isHidden }.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        return PHFetchResult(narrowed(visible.map(PHAsset.init), options))
    }
    static func fetchAssets(with options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        result(SandboxLibrary.shared.read { Array($0.photos.values) }, options)
    }
    static func fetchAssets(withLocalIdentifiers identifiers: [String], options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        let wanted = Set(identifiers)
        return result(SandboxLibrary.shared.read { state in wanted.compactMap { state.photos[$0] } }, options)
    }
    static func fetchAssets(in collection: PHAssetCollection, options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        // Reading a whole album takes a moment when it has thousands of photos. Its cover doesn't.
        let wantsWholeAlbum = (options?.fetchLimit ?? 0) == 0 && !collection.album.isSmart
        if SandboxLibrary.shared.isSlow, wantsWholeAlbum {
            // On the screen's thread it can't wait: the screen would stop. The log says so.
            if Thread.isMainThread { print("[sandbox] «\(collection.album.title)» is read on the screen's thread") } else { Thread.sleep(forTimeInterval: 1.2) }
        }
        // The album as it is now, not as it was when it was looked up.
        return result(SandboxLibrary.shared.read { state in
            (state.albums[collection.localIdentifier]?.photos ?? []).compactMap { state.photos[$0] }
        }, options)
    }
}

nonisolated final class PHAssetCollection: NSObject, @unchecked Sendable {
    let album: SandboxLibrary.Album
    init(_ album: SandboxLibrary.Album) { self.album = album }

    @objc var localIdentifier: String { album.id }
    @objc var title: String? { album.title }
    @objc var localizedTitle: String? { album.title.isEmpty ? nil : album.title }
    var startDate: Date? { dates.min() }
    var endDate: Date? { dates.max() }
    var estimatedAssetCount: Int { album.isSmart ? NSNotFound : album.photos.count }
    func canPerform(_ operation: PHCollectionEditOperation) -> Bool {
        switch operation {
        case .addContent: album.canAdd
        case .removeContent: album.canRemove
        default: !album.isSmart
        }
    }
    private var dates: [Date] { SandboxLibrary.shared.read { state in album.photos.compactMap { state.photos[$0]?.date } } }

    private static func all(_ options: PHFetchOptions?, where isIncluded: (SandboxLibrary.Album) -> Bool) -> PHFetchResult<PHAssetCollection> {
        let found = SandboxLibrary.shared.read { $0.albums.values.filter(isIncluded).sorted { $0.id < $1.id } }
        return PHFetchResult(narrowed(found.map(PHAssetCollection.init), options))
    }
    static func fetchAssetCollections(withLocalIdentifiers identifiers: [String], options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        all(options) { identifiers.contains($0.id) }
    }
    static func fetchAssetCollections(with type: PHAssetCollectionType, subtype: PHAssetCollectionSubtype, options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        all(options) { $0.isSmart == (type == .smartAlbum) }
    }
    static func fetchAssetCollectionsContaining(_ asset: PHAsset, with type: PHAssetCollectionType, options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        all(options) { $0.isSmart == (type == .smartAlbum) && $0.photos.contains(asset.localIdentifier) }
    }
}

nonisolated final class PHAssetResource: NSObject {
    private let bytes: Int64
    private init(_ bytes: Int64) { self.bytes = bytes }
    @objc var fileSize: NSNumber { NSNumber(value: bytes) }
    var dataSize: Int? { Int(bytes) }
    static func assetResources(for asset: PHAsset) -> [PHAssetResource] {
        if SandboxLibrary.shared.isSlow, !Thread.isMainThread { Thread.sleep(forTimeInterval: 0.012) }
        return [PHAssetResource(asset.photo.bytes)]
    }
}

// MARK: - The library

nonisolated struct PHPhotosError: Error {
    enum Code {
        case userCancelled, limitExceeded, accessRestricted, accessUserDenied
        case persistentChangeTokenExpired, persistentChangeDetailsUnavailable
    }
    let code: Code
}

nonisolated final class PHChange: NSObject {}
nonisolated protocol PHPhotoLibraryChangeObserver: AnyObject { func photoLibraryDidChange(_ changeInstance: PHChange) }

nonisolated final class PHPhotoLibrary: NSObject, @unchecked Sendable {
    private static let only = PHPhotoLibrary()
    static func shared() -> PHPhotoLibrary { only }
    static func authorizationStatus(for level: PHAccessLevel) -> PHAuthorizationStatus { SandboxLibrary.shared.access }
    static func requestAuthorization(for level: PHAccessLevel) async -> PHAuthorizationStatus {
        let library = SandboxLibrary.shared
        if library.access == .notDetermined { library.access = await SandboxScreen.askForAccess() }
        return library.access
    }

    func register(_ observer: any PHPhotoLibraryChangeObserver) {
        SandboxLibrary.shared.observe(ObjectIdentifier(observer)) { [weak observer] in observer?.photoLibraryDidChange(PHChange()) }
    }
    func unregisterChangeObserver(_ observer: any PHPhotoLibraryChangeObserver) {
        SandboxLibrary.shared.observe(ObjectIdentifier(observer), nil)
    }
    func performChanges(_ changeBlock: @escaping @Sendable () -> Void) async throws {
        try? await Task.sleep(for: .milliseconds(40)) // Photos never answers at once either.
        try await SandboxLibrary.shared.perform(changeBlock)
    }

    var currentChangeToken: PHPersistentChangeToken { PHPersistentChangeToken(SandboxLibrary.shared.changeCount) }
    func fetchPersistentChanges(since token: PHPersistentChangeToken) throws -> PHPersistentChangeFetchResult {
        guard let changes = SandboxLibrary.shared.changes(since: token.position) else {
            throw PHPhotosError(code: .persistentChangeTokenExpired)
        }
        return PHPersistentChangeFetchResult(changes.enumerated().map { place, change in
            PHPersistentChange(change, PHPersistentChangeToken(token.position + place + 1))
        })
    }

    /// iOS's list for choosing which photos an app may see. Nothing to choose here.
    @MainActor func presentLimitedLibraryPicker(from controller: UIViewController, completionHandler: @escaping ([String]) -> Void) {
        completionHandler([])
    }
}

nonisolated final class PHPersistentChangeToken: NSObject, NSSecureCoding, @unchecked Sendable {
    let position: Int
    init(_ position: Int) { self.position = position }
    static var supportsSecureCoding: Bool { true }
    init?(coder: NSCoder) { position = coder.decodeInteger(forKey: "position") }
    func encode(with coder: NSCoder) { coder.encode(position, forKey: "position") }
}

nonisolated struct PHPersistentObjectChangeDetails {
    let insertedLocalIdentifiers: Set<String>, updatedLocalIdentifiers: Set<String>, deletedLocalIdentifiers: Set<String>
}

nonisolated struct PHPersistentChange {
    private let change: SandboxLibrary.Change
    let changeToken: PHPersistentChangeToken
    init(_ change: SandboxLibrary.Change, _ token: PHPersistentChangeToken) { self.change = change; changeToken = token }
    func changeDetails(for type: PHObjectType) throws -> PHPersistentObjectChangeDetails {
        type == .asset
            ? .init(insertedLocalIdentifiers: change.insertedPhotos, updatedLocalIdentifiers: change.updatedPhotos, deletedLocalIdentifiers: change.deletedPhotos)
            : .init(insertedLocalIdentifiers: change.insertedAlbums, updatedLocalIdentifiers: change.updatedAlbums, deletedLocalIdentifiers: change.deletedAlbums)
    }
}

nonisolated struct PHPersistentChangeFetchResult: Sequence {
    private let changes: [PHPersistentChange]
    init(_ changes: [PHPersistentChange]) { self.changes = changes }
    func makeIterator() -> IndexingIterator<[PHPersistentChange]> { changes.makeIterator() }
}

// MARK: - Changes

nonisolated private func identifiers(in items: any NSFastEnumeration) -> [String] {
    IteratorSequence(NSFastEnumerationIterator(items)).compactMap { ($0 as? PHAsset)?.localIdentifier ?? ($0 as? PHAssetCollection)?.localIdentifier }
}

nonisolated final class PHAssetChangeRequest: NSObject {
    private let id: String
    init(for asset: PHAsset) { id = asset.localIdentifier }
    var isFavorite: Bool {
        get { SandboxLibrary.shared.everything { [id] in $0.photos[id]?.isFavorite ?? false } }
        set { SandboxLibrary.shared.ask(for: .favorite(photo: id, newValue)) }
    }
    static func deleteAssets(_ assets: any NSFastEnumeration) {
        SandboxLibrary.shared.ask(for: .deletePhotos(Set(identifiers(in: assets))))
    }
}

nonisolated final class PHObjectPlaceholder: NSObject {
    let localIdentifier: String
    init(_ id: String) { localIdentifier = id }
}

nonisolated final class PHAssetCollectionChangeRequest: NSObject {
    private let id: String
    private init(id: String) { self.id = id }
    init?(for collection: PHAssetCollection) { id = collection.localIdentifier }

    static func creationRequestForAssetCollection(withTitle title: String) -> PHAssetCollectionChangeRequest {
        let id = SandboxLibrary.shared.nextAlbumID()
        SandboxLibrary.shared.ask(for: .createAlbum(id: id, title: title))
        return PHAssetCollectionChangeRequest(id: id)
    }
    var placeholderForCreatedAssetCollection: PHObjectPlaceholder { PHObjectPlaceholder(id) }
    var title: String {
        get { SandboxLibrary.shared.everything { [id] in $0.albums[id]?.title ?? "" } }
        set { SandboxLibrary.shared.ask(for: .renameAlbum(id: id, title: newValue)) }
    }
    func addAssets(_ assets: any NSFastEnumeration) {
        SandboxLibrary.shared.ask(for: .addToAlbum(id: id, photos: identifiers(in: assets)))
    }
    func removeAssets(_ assets: any NSFastEnumeration) {
        SandboxLibrary.shared.ask(for: .takeOut(album: id, photos: Set(identifiers(in: assets))))
    }
    static func deleteAssetCollections(_ collections: any NSFastEnumeration) {
        SandboxLibrary.shared.ask(for: .deleteAlbums(identifiers(in: collections)))
    }
}
#endif
