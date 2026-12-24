#if CULLA_SANDBOX
import Foundation
import Photos   // Only for Apple's plain lists of values (PHAuthorizationStatus…). They touch nothing.

/// The pretend photo library behind the test app «Culla pruebas».
///
/// It lives in memory, and in one small file inside the test app's own folder:
/// the recipe's name and the list of changes made since. Nothing here can reach
/// the iPhone's real photos (see `SandboxPhotoKit.swift`).
nonisolated final class SandboxLibrary: @unchecked Sendable {
    static let shared = SandboxLibrary()

    struct Photo {
        var id: String
        var date: Date
        var look = SandboxPicture.Look.scenery
        /// Photos with the same scene look almost the same (for duplicates).
        var scene = 0
        var shot = 0
        var isVideo = false
        var isFavorite = false
        var isHidden = false
        /// False for photos in a shared album or synced from a computer.
        var canBeDeleted = true
        var isLandscape = false
        var bytes: Int64 = 2_500_000
        /// A real photo instead of a drawing, and its size. Only for the store (`SandboxStore`).
        var file: String?, pixels: CGSize?
        var seconds: Double?
        var isScreenshot: Bool { look == .screenshot }
        var duration: Double { seconds ?? (isVideo ? 4 : 0) }
        var size: CGSize {
            if let pixels { return pixels }
            if isScreenshot { return CGSize(width: 1206, height: 2622) }
            return isLandscape ? CGSize(width: 4032, height: 3024) : CGSize(width: 3024, height: 4032)
        }
    }

    struct Album {
        var id: String
        var title: String
        var photos: [String] = []
        /// Albums iOS fills by itself, like Screenshots.
        var isSmart = false
        var canAdd = true
        var canRemove = true
    }

    /// What one change did, as Photos' own history tells it.
    struct Change {
        var insertedPhotos: Set<String> = [], updatedPhotos: Set<String> = [], deletedPhotos: Set<String> = []
        var insertedAlbums: Set<String> = [], updatedAlbums: Set<String> = [], deletedAlbums: Set<String> = []
    }

    struct State {
        var photos: [String: Photo] = [:]
        var albums: [String: Album] = [:]
        /// «Recently Deleted»: each photo, and the albums it was in.
        var bin: [String: (photo: Photo, albums: [String])] = [:]
    }

    /// Everything that can be asked of the library, small enough to write down.
    enum Edit: Codable {
        case favorite(photo: String, Bool)
        case hidePhotos(Set<String>)
        case deletePhotos(Set<String>)
        case recoverPhotos(Set<String>)
        case takePhotos(Int, on: Date)
        case createAlbum(id: String, title: String)
        case renameAlbum(id: String, title: String)
        case addToAlbum(id: String, photos: [String])
        case takeOut(album: String, photos: Set<String>)
        case deleteAlbums([String])
    }

    /// The file: how the library was made, and what happened since.
    private struct Diary: Codable {
        var recipe: SandboxRecipe
        var madeOn: Date
        var access: Int
        var albumsMade = 0
        var changes: [[Edit]] = []
    }

    /// The answer to iOS's "Allow Culla to delete…?" message.
    enum DeleteAnswer: String { case ask, allow, deny, fail }

    private let lock = NSRecursiveLock()
    private var state = State()
    private var history: [Change] = []
    private var diary = Diary(recipe: .normal, madeOn: .now, access: PHAuthorizationStatus.authorized.rawValue)
    private var file: URL?
    /// The change being put together inside `performChanges`.
    private var draft: [Edit]?
    private var observers: [ObjectIdentifier: () -> Void] = [:]
    private var questions = 0
    /// Checks on the Mac answer by themselves; the test app asks on screen.
    var answer = DeleteAnswer.ask
    /// Makes the slow parts of Photos slow, so the robot can look at them.
    var isSlow = false

    // MARK: - Opening it

    /// Loads the last run's library, or makes it again from the recipe.
    func open(file: URL?, startOver: SandboxRecipe?, now: Date = .now) {
        lock.withLock {
            self.file = file
            if startOver == nil, let saved = savedDiary() {
                diary = saved
            } else {
                diary = Diary(recipe: startOver ?? .normal, madeOn: now, access: PHAuthorizationStatus.authorized.rawValue)
            }
            state = diary.recipe.library(now: diary.madeOn)
            history = diary.changes.map { edits in
                var change = Change()
                for edit in edits { Self.apply(edit, to: &state, noting: &change) }
                return change
            }
            save()
        }
        report()
    }

    private func savedDiary() -> Diary? {
        guard let file, FileManager.default.fileExists(atPath: file.path) else { return nil }
        do {
            return try JSONDecoder().decode(Diary.self, from: Data(contentsOf: file))
        } catch {
            print("[sandbox] the pretend library's file can't be read, starting over: \(error)")
            return nil
        }
    }

    private func save() {
        guard let file else { return }
        do {
            try JSONEncoder().encode(diary).write(to: file, options: .atomic)
        } catch {
            print("[sandbox] couldn't save the pretend library: \(error)")
        }
    }

    // MARK: - Reading it

    /// The library as Culla sees it: nothing without access, and only a few
    /// photos and Culla's own albums with limited access.
    func read<T>(_ body: (State) -> T) -> T {
        lock.withLock {
            switch PHAuthorizationStatus(rawValue: diary.access) {
            case .authorized: return body(state)
            case .limited:
                let shared = state.photos.values.sorted { $0.date > $1.date }.prefix(20)
                return body(State(photos: Dictionary(uniqueKeysWithValues: shared.map { ($0.id, $0) }),
                                  albums: state.albums.filter { $0.key.hasPrefix(Self.madeByCulla) }))
            default: return body(State())
            }
        }
    }

    /// The whole library, whatever Culla is allowed to see.
    func everything<T>(_ body: (State) -> T) -> T { lock.withLock { body(state) } }

    var access: PHAuthorizationStatus {
        get { lock.withLock { PHAuthorizationStatus(rawValue: diary.access) ?? .notDetermined } }
        set { lock.withLock { diary.access = newValue.rawValue; save() }; report() }
    }

    var changeCount: Int { lock.withLock { history.count } }
    func changes(since position: Int) -> [Change]? {
        lock.withLock { position <= history.count ? Array(history[position...]) : nil }
    }

    // MARK: - Changing it

    static let madeByCulla = "album-nuevo-"

    /// A new album's identifier, known before the change is done, like in Photos.
    func nextAlbumID() -> String {
        lock.withLock {
            diary.albumsMade += 1
            return "\(Self.madeByCulla)\(diary.albumsMade)"
        }
    }

    /// Asks for a change. Only inside `performChanges`, like in Photos.
    func ask(for edit: Edit) {
        lock.withLock {
            guard draft != nil else {
                fatalError("[sandbox] change asked for outside performChanges, which Photos doesn't allow either")
            }
            draft?.append(edit)
        }
    }

    /// One `performChanges`: gathers what it asks for, puts iOS's question on
    /// screen if it deletes photos, and then does all of it or nothing.
    func perform(_ block: () -> Void) async throws {
        let edits = lock.withLock { () -> [Edit] in
            draft = []
            block()
            defer { draft = nil }
            return draft ?? []
        }
        guard access == .authorized || access == .limited else { throw PHPhotosError(code: .accessUserDenied) }

        let doomed = edits.reduce(into: Set<String>()) { all, edit in
            if case .deletePhotos(let ids) = edit { all.formUnion(ids) }
        }
        if !doomed.isEmpty {
            // iOS turns down the whole batch when it has one it can't delete.
            guard everything({ state in doomed.allSatisfy { state.photos[$0]?.canBeDeleted != false } }) else {
                throw PHPhotosError(code: .accessRestricted)
            }
            try await askToDelete(doomed.count)
        } else if isSlow {
            try? await Task.sleep(for: .seconds(1))
        }
        commit(edits)
    }

    private func askToDelete(_ count: Int) async throws {
        lock.withLock { questions += 1 }
        report()
        switch answer {
        case .allow: return
        case .deny: throw PHPhotosError(code: .userCancelled)
        case .fail: throw PHPhotosError(code: .accessRestricted)
        case .ask:
            guard await SandboxScreen.askToDelete(count) else { throw PHPhotosError(code: .userCancelled) }
            // Long enough for the robot to try something else meanwhile.
            if isSlow { try? await Task.sleep(for: .seconds(4)) }
        }
    }

    /// What a person does in the Photos app, behind Culla's back.
    func fromPhotos(_ edits: [Edit]) { commit(edits) }

    private func commit(_ edits: [Edit]) {
        guard !edits.isEmpty else { return }
        let tell = lock.withLock { () -> [() -> Void] in
            var change = Change()
            for edit in edits { Self.apply(edit, to: &state, noting: &change) }
            history.append(change)
            diary.changes.append(edits)
            save()
            return Array(observers.values)
        }
        report()
        DispatchQueue.global().async { tell.forEach { $0() } }
    }

    private static func apply(_ edit: Edit, to state: inout State, noting change: inout Change) {
        switch edit {
        case .favorite(let id, let isFavorite):
            state.photos[id]?.isFavorite = isFavorite
            change.updatedPhotos.insert(id)
        case .hidePhotos(let ids):
            ids.forEach { state.photos[$0]?.isHidden = true }
            change.updatedPhotos.formUnion(ids)
        case .deletePhotos(let ids):
            for id in ids {
                guard let photo = state.photos.removeValue(forKey: id) else { continue }
                state.bin[id] = (photo, state.albums.values.filter { $0.photos.contains(id) }.map(\.id))
                change.deletedPhotos.insert(id)
            }
            for (key, album) in state.albums where album.photos.contains(where: ids.contains) {
                state.albums[key]?.photos.removeAll(where: ids.contains)
                change.updatedAlbums.insert(key)
            }
        case .recoverPhotos(let ids):
            for id in ids {
                guard let (photo, albums) = state.bin.removeValue(forKey: id) else { continue }
                state.photos[id] = photo
                albums.forEach { state.albums[$0]?.photos.append(id) }
                change.insertedPhotos.insert(id)
                change.updatedAlbums.formUnion(albums)
            }
        case .takePhotos(let count, let date):
            for place in 1...count {
                let id = String(format: "nueva-%02d", place)
                var photo = Photo(id: id, date: date.addingTimeInterval(Double(place)))
                photo.scene = SandboxPicture.clearScenes[place % SandboxPicture.clearScenes.count]
                state.photos[id] = photo
                change.insertedPhotos.insert(id)
            }
        case .createAlbum(let id, let title):
            state.albums[id] = Album(id: id, title: title)
            change.insertedAlbums.insert(id)
        case .renameAlbum(let id, let title):
            state.albums[id]?.title = title
            change.updatedAlbums.insert(id)
        case .addToAlbum(let id, let photos):
            let already = Set(state.albums[id]?.photos ?? [])
            state.albums[id]?.photos += photos.filter { !already.contains($0) }
            change.updatedAlbums.insert(id)
        case .takeOut(let id, let photos):
            state.albums[id]?.photos.removeAll(where: photos.contains)
            change.updatedAlbums.insert(id)
        case .deleteAlbums(let ids):
            for id in ids where state.albums.removeValue(forKey: id) != nil { change.deletedAlbums.insert(id) }
        }
    }

    func observe(_ key: ObjectIdentifier, _ block: (() -> Void)?) { lock.withLock { observers[key] = block } }

    // MARK: - What the robot reads

    /// How the library is right now. The robot reads it from the screen
    /// (`SandboxScreen`) to check that an album ended up as it should.
    struct Report: Codable {
        struct AlbumLine: Codable { var name: String, id: String, count: Int, photos: [String] }
        var photos: Int
        var questions: Int
        var access: Int
        var albums: [AlbumLine]
        var favorites: [String]
        var deleted: [String]
    }

    func currentReport() -> Report {
        lock.withLock {
            Report(
                photos: state.photos.count, questions: questions, access: diary.access,
                albums: state.albums.values.filter { !$0.isSmart }.sorted { $0.id < $1.id }.map {
                    .init(name: $0.title, id: $0.id, count: $0.photos.count, photos: Array($0.photos.prefix(40)))
                },
                favorites: Array(state.photos.values.filter(\.isFavorite).map(\.id).sorted().prefix(60)),
                deleted: Array(history.reduce(into: Set<String>()) { $0.formUnion($1.deletedPhotos) }.sorted().prefix(60))
            )
        }
    }

    private func report() {
        let report = currentReport()
        Task { @MainActor in SandboxScreen.show(report) }
    }
}
#endif
