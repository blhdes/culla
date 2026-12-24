#if CULLA_SANDBOX
import Photos   // Only for PHAuthorizationStatus.
import SwiftData
import UIKit

/// Gets the test app ready before Culla reads anything.
///
/// The robot says how it wants to find it through the launch environment.
/// Opened by hand there's none of that: the library is the one of last time.
///
/// - `SANDBOX_TEST`: the check's name, for the log.
/// - `SANDBOX_START_OVER`: `normal`, `big` or `empty`. As if just installed. Or `store`,
///   the one of the App Store screenshots, already in use.
/// - `SANDBOX_ACCESS`: `ask`, `none` or `limited`.
/// - `SANDBOX_GALLERIES`: albums already imported and on for swiping, by identifier.
/// - `SANDBOX_TRASH`: photos already dismissed: how many, or which.
/// - `SANDBOX_HISTORY`: `1`, some weeks of sessions already behind, into those galleries.
/// - `SANDBOX_DAY`: `2020-03-02`, the day Home starts from, as if the last session had been left there.
/// - `SANDBOX_CLOSED` and `SANDBOX_AWAY`: what someone did in the Photos app while
///   Culla was closed, or while it was in the background (see `edits(from:)`).
/// - `SANDBOX_SLOW`: albums and sizes take as long to read as in a big real library,
///   and every change takes a second to be saved.
enum SandboxStart {
    static let bundleIdentifier = "agu.culla.pruebas"

    static func run() {
        // Starting over erases the app's own data: never in the real Culla.
        guard Bundle.main.bundleIdentifier == bundleIdentifier else {
            fatalError("[sandbox] the pretend library is only for \(bundleIdentifier)")
        }
        let wanted = ProcessInfo.processInfo.environment
        if let test = wanted["SANDBOX_TEST"] { print("[sandbox] ── \(test) ──") }
        let library = SandboxLibrary.shared
        let recipe = wanted["SANDBOX_START_OVER"].map { SandboxRecipe(rawValue: $0) ?? .normal }
        if recipe != nil { forgetEverything() }

        let folder = URL.applicationSupportDirectory
        do {
            // iOS doesn't make it: SwiftData does, but later.
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            print("[sandbox] couldn't make the folder for the pretend library: \(error)")
        }
        library.isSlow = wanted["SANDBOX_SLOW"] != nil
        library.open(file: folder.appendingPathComponent("SandboxLibrary.json"), startOver: recipe)
        switch wanted["SANDBOX_ACCESS"] {
        case "ask": library.access = .notDetermined
        case "none": library.access = .denied
        case "limited": library.access = .limited
        default: break
        }
        library.fromPhotos(edits(from: wanted["SANDBOX_CLOSED"]))

        fill(galleries: words(wanted["SANDBOX_GALLERIES"]), trash: words(wanted["SANDBOX_TRASH"]))
        if wanted["SANDBOX_HISTORY"] != nil { fillHistory() }
        if recipe == .store { SandboxStore.fill() }
        if let day = wanted["SANDBOX_DAY"] {
            do {
                UserDefaults.standard.set(try Date("\(day)T12:00:00Z", strategy: .iso8601), forKey: "lastSelectedDate")
            } catch {
                fatalError("[sandbox] «\(day)» isn't a day: \(error)")
            }
        }
        SandboxScreen.start()

        guard let whileAway = wanted["SANDBOX_AWAY"] else { return }
        var hasLeft = false, isPending = true
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { hasLeft = true }
        }
        // iOS can also send this one when it opens, so it only counts after leaving.
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                guard isPending, hasLeft else { return }
                isPending = false
                print("[sandbox] while Culla was away: \(whileAway)")
                library.fromPhotos(edits(from: whileAway))
            }
        }
    }

    // MARK: - As if just installed

    /// Erases the test app's own data: galleries, trash, stats, settings and
    /// caches. The robot's log stays, or each check would erase the last one's.
    private static func forgetEverything() {
        UserDefaults.standard.removePersistentDomain(forName: bundleIdentifier)
        for folder in [URL.applicationSupportDirectory, URL.cachesDirectory, URL.temporaryDirectory] {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            where name != DeviceTestLog.fileName {
                do {
                    try FileManager.default.removeItem(at: folder.appendingPathComponent(name))
                } catch {
                    // iOS keeps a few files of its own in there.
                    print("[sandbox] couldn't erase \(name): \(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - With things already in it

    /// Leaves galleries imported and photos in the trash, as Culla would have
    /// saved them, so a check doesn't spend minutes getting there by hand.
    private static func fill(galleries: [String], trash: [String]) {
        guard !galleries.isEmpty || !trash.isEmpty, let container = CullaStore.open() else { return }
        let context = ModelContext(container)
        let state = SandboxLibrary.shared.everything { $0 }

        var active: [UUID] = []
        for (order, identifier) in galleries.enumerated() {
            guard let album = state.albums[identifier] else { fatalError("[sandbox] no album called \(identifier)") }
            let gallery = Gallery(name: album.title, displayOrder: order, albumIdentifier: album.id)
            context.insert(gallery)
            let records = album.photos.filter { state.photos[$0]?.isHidden == false }.map { SortedPhoto(assetIdentifier: $0, isImported: true) }
            records.forEach { context.insert($0) }
            gallery.link(records)
            if active.count < 10 { active.append(gallery.id) }
        }

        let dismissed: [String]
        if trash.count == 1, let count = Int(trash[0]) {
            dismissed = Array(state.photos.keys.filter { $0.hasPrefix("suelta") }.sorted().prefix(count))
        } else {
            dismissed = trash
        }
        for identifier in dismissed {
            guard state.photos[identifier] != nil else { fatalError("[sandbox] no photo called \(identifier)") }
            context.insert(DismissedPhoto(assetIdentifier: identifier))
        }

        do {
            try context.save()
            guard !active.isEmpty else { return }
            UserDefaults.standard.set(try JSONEncoder().encode(Set(active)), forKey: "sidebarGalleryIDs")
            UserDefaults.standard.set(true, forKey: "hasInitializedSidebar")
        } catch {
            fatalError("[sandbox] couldn't leave the galleries and the trash ready: \(error)")
        }
    }

    /// Photos sorted and deleted on each day, today first: six days in a row, some
    /// more before, and the best streak at the start, nine days.
    private static let history = [
        (9, 4), (6, 2), (14, 7), (4, 1), (10, 5), (7, 3), (0, 0), (0, 0), (8, 2), (5, 0), (0, 0), (12, 6), (3, 1), (6, 2),
        (9, 0), (0, 0), (0, 0), (4, 2), (7, 3), (0, 0), (5, 1), (8, 4), (6, 0), (0, 0), (0, 0), (0, 0), (10, 3), (4, 2),
        (0, 0), (7, 1), (5, 2), (0, 0), (9, 5), (0, 0), (0, 0), (3, 0), (6, 1),
        (0, 0), (4, 1), (2, 0), (5, 2), (3, 0), (4, 1), (2, 0), (6, 3), (3, 1), (4, 0),
    ]

    /// Sorts the oldest photos into the galleries there are, the first ones the
    /// fullest, and leaves Home on the next photo.
    private static func fillHistory() {
        guard let container = CullaStore.open() else { return }
        let context = ModelContext(container)
        let photos = SandboxLibrary.shared.everything { $0 }.photos.keys.filter { $0.hasPrefix("suelta") }.sorted()
        let galleries = context.fetchOrLog(FetchDescriptor<Gallery>(sortBy: [SortDescriptor(\.displayOrder)]), "the galleries")
        guard !galleries.isEmpty else { fatalError("[sandbox] the history needs galleries") }

        // Of every ten photos, four go to the first gallery, three to the second…
        let turns = [0, 1, 0, 2, 1, 0, 3, 1, 0, 4]
        var place = 0
        for (daysAgo, day) in history.enumerated() {
            guard let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Calendar.current.startOfDay(for: .now)) else { continue }
            for _ in 0..<day.0 {
                let photo = SortedPhoto(assetIdentifier: photos[place], gallery: galleries[turns[place % turns.count] % galleries.count])
                photo.sortedAt = date
                context.insert(photo)
                place += 1
            }
            if day.1 > 0 { context.insert(DailyStats(date: date, skipped: day.1, deletedCount: day.1, favourited: 1)) }
        }
        context.saveOrLog("the history")

        let deleted = history.reduce(0) { $0 + $1.1 }
        let defaults = UserDefaults.standard
        defaults.set(deleted, forKey: "totalDeletedPhotos")
        defaults.set(Double(deleted) * 6_400_000, forKey: "totalReclaimedBytes")
        defaults.set(38, forKey: "totalSkippedPhotos")
        defaults.set(17, forKey: "totalFavouritedPhotos")
        if let next = SandboxLibrary.shared.everything({ $0 }).photos[photos[place]] {
            StartPointMemory.remember(place: next.date, inAlbum: nil)
        }
    }

    // MARK: - What someone did in Photos

    /// `delete playa-01 suelta-*; recover playa-01; take 2; hide viaje-01; take-out album-viaje viaje-03; delete-album album-viaje`
    private static func edits(from text: String?) -> [SandboxLibrary.Edit] {
        (text ?? "").split(separator: ";").map { order in
            let parts = words(String(order).replacingOccurrences(of: ",", with: " "))
            switch parts.first {
            case "delete" where parts.count > 1: return .deletePhotos(photos(parts.dropFirst()))
            case "recover" where parts.count > 1: return .recoverPhotos(Set(parts.dropFirst()))
            case "hide" where parts.count > 1: return .hidePhotos(photos(parts.dropFirst()))
            case "take" where parts.count == 2: return .takePhotos(Int(parts[1]) ?? 1, on: .now)
            case "take-out" where parts.count > 2: return .takeOut(album: parts[1], photos: photos(parts.dropFirst(2)))
            case "delete-album" where parts.count > 1: return .deleteAlbums(Array(parts.dropFirst()))
            default: fatalError("[sandbox] don't understand «\(order)»")
            }
        }
    }

    /// `suelta-*` stands for all the photos of that name.
    private static func photos(_ names: ArraySlice<String>) -> Set<String> {
        let all = SandboxLibrary.shared.everything { $0.photos.keys }
        return names.reduce(into: Set<String>()) { found, name in
            if name.hasSuffix("*") {
                found.formUnion(all.filter { $0.hasPrefix(name.dropLast()) })
            } else {
                found.insert(name)
            }
        }
    }

    private static func words(_ text: String?) -> [String] {
        (text ?? "").split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
    }
}
#endif
