#if CULLA_SANDBOX
import ImageIO
import SwiftData
import UIKit

/// The library of the App Store screenshots: the one of someone who has been
/// using Culla for a year. Only `SANDBOX_START_OVER=store` opens it.
///
/// Its photos are real ones, chosen by hand. They aren't in the repo, which is
/// public: `scripts/device-test/device-test.sh shots` copies them to the test app.
/// What it all has to add up to is in the vault: Projects/Culla/Phases/
/// phase-store-screenshots.md.
nonisolated enum SandboxStore {
    static let folder = URL.documentsDirectory.appending(path: "StorePhotos", directoryHint: .isDirectory)

    // MARK: - The galleries

    struct Album {
        /// By language. The emoji goes last, so the names line up.
        let names: [String: String]
        let count: Int
        let color: String
        /// The photo everyone sees: an album's cover is its newest one.
        let cover: String
        /// The rest, in the order they show when it's open.
        let files: [String]

        var name: String { names[SandboxStore.language] ?? names["en"] ?? "" }
    }

    static var language: String { Bundle.main.preferredLocalizations.first ?? "en" }

    static let albums = [
        Album(
            names: [
                "en": "airplane mode ✈️", "es": "modo avión ✈️", "de": "flugmodus ✈️", "fr": "mode avion ✈️",
                "it": "modalità aereo ✈️", "ja": "機内モード ✈️", "pt-BR": "modo avião ✈️", "zh-Hans": "飞行模式 ✈️",
            ],
            count: 1_284, color: "#5500FF", cover: "03",
            files: [
                "04", "44", "11", "27", "34", "05", "12", "38", "16", "21", "41", "02",
                "31", "22", "29", "40", "25", "01", "35", "10", "37", "07",
            ]
        ),
        Album(
            names: [
                "en": "if i lived here", "es": "si viviera aquí", "de": "wohnte ich hier", "fr": "si j’habitais ici",
                "it": "se vivessi qui", "ja": "ここに住んだら", "pt-BR": "se eu morasse aqui", "zh-Hans": "如果住这里",
            ],
            count: 638, color: "#FFAA00", cover: "04", files: ["16", "27", "40", "10", "36", "19", "31"]
        ),
        Album(
            names: [
                "en": "silent movie 🖤", "es": "cine mudo 🖤", "de": "stummfilm 🖤", "fr": "film muet 🖤",
                "it": "film muto 🖤", "ja": "無声映画 🖤", "pt-BR": "cinema mudo 🖤", "zh-Hans": "默片 🖤",
            ],
            count: 521, color: "#FF2D78", cover: "41",
            files: ["44", "38", "40", "35", "31", "42", "37", "34", "43", "39", "32", "36"]
        ),
        Album(
            names: [
                "en": "the boss 🐈", "es": "el jefe 🐈", "de": "der chef 🐈", "fr": "le patron 🐈",
                "it": "il capo 🐈", "ja": "ボス 🐈", "pt-BR": "o chefe 🐈", "zh-Hans": "老大 🐈",
            ],
            count: 412, color: "#FF6600", cover: "20", files: ["20"]
        ),
        Album(
            names: [
                "en": "salty hair 🌊", "es": "sal en el pelo 🌊", "de": "salz im haar 🌊", "fr": "cheveux salés 🌊",
                "it": "sale tra i capelli 🌊", "ja": "潮の香り 🌊", "pt-BR": "sal no cabelo 🌊", "zh-Hans": "海的味道 🌊",
            ],
            // Not the beach: that one is the photo being swiped into it.
            count: 347, color: "#00AAFF", cover: "37", files: ["32", "38", "02"]
        ),
        Album(
            names: [
                "en": "phone eats first 🍮", "es": "primero la foto 🍮", "de": "erst das foto 🍮", "fr": "la photo d’abord 🍮",
                "it": "prima la foto 🍮", "ja": "まずは写真 🍮", "pt-BR": "primeiro a foto 🍮", "zh-Hans": "手机先吃 🍮",
            ],
            count: 256, color: "#FF0040", cover: "17", files: ["18", "23"]
        ),
        Album(
            names: [
                "en": "five more minutes", "es": "cinco minutos más", "de": "noch fünf minuten", "fr": "encore cinq minutes",
                "it": "altri cinque minuti", "ja": "あと五分", "pt-BR": "só mais cinco minutos", "zh-Hans": "再待五分钟",
            ],
            count: 173, color: "#FFE600", cover: "02", files: ["29", "03", "28"]
        ),
        Album(
            names: [
                "en": "other people’s gardens", "es": "jardines ajenos", "de": "fremde gärten", "fr": "jardins des autres",
                "it": "giardini altrui", "ja": "よその庭", "pt-BR": "jardins alheios", "zh-Hans": "别人的花园",
            ],
            count: 94, color: "#39FF14", cover: "08", files: ["26", "15", "42", "30", "25"]
        ),
    ]
    static func identifier(ofAlbum place: Int) -> String { "album-tienda-\(place + 1)" }

    // MARK: - What it adds up to

    static let sorted = albums.reduce(0) { $0 + $1.count }
    static let deleted = 2_310, freed = 7.4e9, skipped = 468, favorited = 312
    /// Still to go: a few from before the place where the last session ended, and nearly all since.
    static let leftBefore = 500, leftAfter = 3_666
    /// Sorted lately, out of turn: the ones from the shortcut for new photos.
    static let sortedAfter = 225, new = 36

    /// The last session ended at this photo: a day at the beach.
    private static let firstPhoto = DateComponents(year: 2018, month: 3, day: 3), place = DateComponents(year: 2023, month: 6, day: 14, hour: 18, minute: 20)
    private static let burst = DateComponents(year: 2024, month: 10, day: 12, hour: 12, minute: 4, second: 12)
    private static func date(_ parts: DateComponents) -> Date { Calendar.current.date(from: parts) ?? .distantPast }

    /// The seconds of a video in the trash, and its megabytes, by its place.
    private static let videos = [1: (14.0, 214), 8: (9.0, 142), 13: (23.0, 342), 18: (6.0, 96), 21: (11.0, 168)]
    private static let trash = 24

    // MARK: - Making it

    /// Every photo with its date and its file, and the eight albums.
    static func library(now: Date) -> SandboxLibrary.State {
        let files = files()
        let ordinary = files.keys.filter { !$0.contains("-") }.sorted()
        guard ordinary.count >= 40, files["mala-24"] != nil, files["pareja-4"] != nil else {
            fatalError("[sandbox] the photos of the store aren't in \(folder.path): device-test.sh shots copies them")
        }
        var state = SandboxLibrary.State()
        func add(_ id: String, _ date: Date, file: String, _ change: (inout SandboxLibrary.Photo) -> Void = { _ in }) {
            var photo = SandboxLibrary.Photo(id: id, date: date)
            photo.file = file
            photo.pixels = files[file]
            photo.bytes = 3_200_000
            change(&photo)
            state.photos[id] = photo
        }

        let resume = date(place), firstDay = Calendar.current.startOfDay(for: resume)
        let before = dates(sorted - sortedAfter + leftBefore, from: date(firstPhoto), to: firstDay)
        let after = dates(sortedAfter + leftAfter - 3 - 4, from: firstDay.addingTimeInterval(86_400), to: now)
        // What's left goes by one in eight before, and nearly all after.
        let lately = (after.count - new - 2 * sortedAfter)..<(after.count - new)
        let isDone = before.indices.map { !($0 % 8 == 3 && $0 / 8 < leftBefore) } + after.indices.map { lately.contains($0) && $0 % 2 == lately.lowerBound % 2 }

        var given = albums.map { _ in 0 }, members = albums.map { _ in [String]() }, turn = 0
        for (index, date) in (before + after).enumerated() {
            let id = String(format: "tienda-%05d", index)
            guard isDone[index] else {
                // Seven has nothing in common with forty: no photo is near itself.
                add(id, date, file: ordinary[index * 7 % ordinary.count])
                continue
            }
            // To the album that's furthest behind its share.
            turn += 1
            let album = albums.indices.max {
                Double(albums[$0].count * turn) / Double(sorted) - Double(given[$0]) < Double(albums[$1].count * turn) / Double(sorted) - Double(given[$1])
            } ?? 0
            let isNewest = given[album] == albums[album].count - 1
            add(id, date, file: isNewest ? albums[album].cover : albums[album].files[given[album] % albums[album].files.count])
            given[album] += 1
            members[album].append(id)
        }

        // The first three to go: the beach, and what shows beside it on Home.
        for (index, file) in ["01", "29", "08"].enumerated() {
            add("tienda-playa-\(index + 1)", resume.addingTimeInterval(Double(index) * 1_500), file: file)
        }
        // The same street four times in a few seconds. The picker shows this name first.
        for index in 1...4 {
            add("rafaga-0\(index)", date(burst).addingTimeInterval(Double(index - 1) * 3), file: "pareja-\(index)")
        }
        for index in 1...trash {
            add(String(format: "tienda-mala-%02d", index), firstDay.addingTimeInterval(Double(-index) * 40_000), file: String(format: "mala-%02d", index)) { photo in
                guard let (seconds, megabytes) = videos[index] else { return }
                photo.isVideo = true
                photo.seconds = seconds
                photo.bytes = Int64(megabytes) * 1_000_000
            }
        }
        // One of each, for the wall behind Home: it takes them from the favorites.
        for file in ordinary {
            guard let id = state.photos.values.filter({ $0.file == file && $0.id.hasPrefix("tienda-0") }).map(\.id).min() else { continue }
            state.photos[id]?.isFavorite = true
        }
        for (index, album) in albums.enumerated() {
            let id = identifier(ofAlbum: index)
            state.albums[id] = .init(id: id, title: album.name, photos: members[index])
        }
        return state
    }

    /// `count` dates in order: more each year, more in summer and at Christmas,
    /// and with quiet days between the busy ones.
    private static func dates(_ count: Int, from start: Date, to end: Date) -> [Date] {
        let calendar = Calendar.current
        let season = [0.8, 0.6, 0.9, 1.25, 1.0, 1.2, 1.7, 2.1, 1.1, 0.85, 0.7, 1.45]
        let holiday = date(burst)
        var days: [(day: Date, until: Double)] = [], total = 0.0, day = calendar.startOfDay(for: start), place = 0
        while day < end {
            let parts = calendar.dateComponents([.year, .month], from: day)
            let years = Double((parts.year ?? 2018) - 2018)
            let monthly = noise((parts.year ?? 0) * 12 + (parts.month ?? 0)), daily = noise(place &* 31 + 7)
            var weight = season[(parts.month ?? 1) - 1] * (0.75 + years * 0.07) * (0.6 + monthly * 0.9)
            weight *= daily < 0.45 ? 0.02 : (daily > 0.93 ? 5 : 1)
            // Nothing near the street: the search for duplicates looks an hour around.
            if calendar.isDate(day, inSameDayAs: holiday) { weight = 0 }
            total += weight
            days.append((day, total))
            place += 1
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? end
        }
        var found: [Date] = [], today = 0
        for index in 0..<count {
            let target = (Double(index) + 0.5) / Double(count) * total
            while days[today].until < target { today += 1 }
            let start = today == 0 ? 0 : days[today - 1].until
            let share = (target - start) / (days[today].until - start)
            // Between nine in the morning and nine at night, and never later than now.
            let last = min(43_200, end.timeIntervalSince(days[today].day) - 32_400)
            found.append(days[today].day.addingTimeInterval(last > 0 ? 32_400 + share * last : share * max(end.timeIntervalSince(days[today].day), 1)))
        }
        return found
    }

    /// From 0 to 1, and always the same for the same number.
    private static func noise(_ seed: Int) -> Double {
        var value = UInt64(truncatingIfNeeded: seed &* 2_654_435_761 &+ 40_503)
        value = (value ^ (value >> 15)) &* 0x2C1B_3C6D_9E37_79B9
        value ^= value >> 31
        return Double(value % 10_000) / 10_000
    }

    // MARK: - What Culla knows about it

    /// Photos sorted on each day, by how many days ago: twelve days in a row
    /// until today, and the best streak, a month long, some weeks before.
    static func sortedByDay() -> [Int: Int] {
        var days: [Int: Int] = [:]
        for (ago, count) in [58, 41, 73, 36, 64, 52, 47, 39, 55, 28, 61, 44].enumerated() { days[ago] = count }
        for (ago, count) in [14: 33, 16: 47, 17: 29, 20: 52, 21: 38, 24: 41] { days[ago] = count }
        for ago in 60..<91 { days[ago] = 22 + Int(noise(ago) * 34) }
        var ago = 95
        while days.values.reduce(0, +) < sorted {
            // Three days on, some off.
            if ago % 5 < 3 { days[ago] = min(18 + Int(noise(ago) * 36), sorted - days.values.reduce(0, +)) }
            ago += 1
        }
        return days
    }

    /// Leaves it as it would be after all those sessions.
    @MainActor static func fill() {
        guard let container = CullaStore.open() else { return }
        let context = ModelContext(container), calendar = Calendar.current
        let state = SandboxLibrary.shared.everything { $0 }
        let today = calendar.startOfDay(for: .now)
        func day(_ ago: Int) -> Date { calendar.date(byAdding: .day, value: -ago, to: today) ?? today }

        // The oldest photos were sorted first.
        let sessions = sortedByDay().sorted { $0.key > $1.key }
        let done = albums.indices.flatMap { album in
            (state.albums[identifier(ofAlbum: album)]?.photos ?? []).map { (id: $0, album: album) }
        }.sorted { $0.id < $1.id }
        var records = albums.map { _ in [SortedPhoto]() }, next = 0, toDelete = deleted
        for (index, session) in sessions.enumerated() {
            for place in 0..<session.value {
                let record = SortedPhoto(assetIdentifier: done[next].id)
                record.sortedAt = day(session.key).addingTimeInterval(Double(place))
                context.insert(record)
                records[done[next].album].append(record)
                next += 1
            }
            let isLast = index == sessions.count - 1
            let gone = isLast ? toDelete : min(toDelete, session.value * deleted / sorted + (index % 3 == 0 ? 3 : -1))
            toDelete -= gone
            context.insert(DailyStats(date: day(session.key), skipped: 4, deletedCount: gone, favourited: 3))
        }
        var active: Set<UUID> = []
        for (index, album) in albums.enumerated() {
            let gallery = Gallery(name: album.name, colorHex: album.color, displayOrder: index, albumIdentifier: identifier(ofAlbum: index))
            context.insert(gallery)
            gallery.link(records[index])
            active.insert(gallery.id)
        }
        for index in 1...trash {
            let photo = DismissedPhoto(assetIdentifier: String(format: "tienda-mala-%02d", index))
            photo.dismissedAt = Date.now.addingTimeInterval(Double(-index) * 60)
            context.insert(photo)
        }

        let defaults = UserDefaults.standard
        do {
            try context.save()
            defaults.set(try JSONEncoder().encode(active), forKey: "sidebarGalleryIDs")
        } catch {
            fatalError("[sandbox] couldn't leave the store's library ready: \(error)")
        }
        defaults.set(true, forKey: "hasInitializedSidebar")
        // What this person has chosen in Settings: the icon's violet, and a wall that can be seen.
        defaults.set("custom", forKey: "accentColorMode")
        defaults.set("#5500FF", forKey: "customAccentHex")
        defaults.set(3.0, forKey: "backgroundBlur")
        defaults.set(deleted, forKey: "totalDeletedPhotos")
        defaults.set(freed, forKey: "totalReclaimedBytes")
        defaults.set(skipped, forKey: "totalSkippedPhotos")
        defaults.set(favorited, forKey: "totalFavouritedPhotos")
        // The last ones came after it.
        let dates = state.photos.values.filter { $0.id.hasPrefix("tienda-0") }.map(\.date).sorted()
        StartPointMemory.sessionEnded(at: dates[dates.count - new].addingTimeInterval(-1))
        // After it: this one also writes down when, and the first date stays.
        StartPointMemory.remember(place: date(place), inAlbum: nil)
    }

    // MARK: - The files

    /// Their names, without the extension, and their sizes.
    private static func files() -> [String: CGSize] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.pathExtension == "jpg" }.reduce(into: [:]) { found, url in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let details = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = details[kCGImagePropertyPixelWidth] as? Int, let height = details[kCGImagePropertyPixelHeight] as? Int
            else { return print("[sandbox] \(url.lastPathComponent) can't be read") }
            found[url.deletingPathExtension().lastPathComponent] = CGSize(width: width, height: height)
        }
    }

    /// Thousands of thumbnails come from forty files, so each size is read once.
    /// `NSCache` can be used from any thread.
    private nonisolated(unsafe) static let ready = NSCache<NSString, UIImage>()

    static func image(_ file: String, full: CGSize, fitting target: CGSize) -> UIImage? {
        let scale = target.width <= 0 ? 1 : min(1, max(target.width / full.width, target.height / full.height))
        let longest = Int((max(full.width, full.height) * scale).rounded(.up))
        let key = "\(file) \(longest)" as NSString
        if let image = ready.object(forKey: key) { return image }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: longest] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(folder.appending(path: "\(file).jpg") as CFURL, nil),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        else {
            print("[sandbox] \(file).jpg can't be read")
            return nil
        }
        let image = UIImage(cgImage: picture)
        ready.setObject(image, forKey: key)
        return image
    }

    // MARK: - The photo in the air

    /// `SANDBOX_HOLD`: a finger that has dragged the card this far towards the
    /// galleries and is still down, over one of them, counted from the top. A
    /// picture can't be taken while the robot's own finger is moving.
    static let hold: (distance: CGFloat, row: Int)? = {
        let parts = (ProcessInfo.processInfo.environment["SANDBOX_HOLD"] ?? "").split(separator: " ").compactMap { Double($0) }
        return parts.count == 2 ? (parts[0], Int(parts[1])) : nil
    }()
}

extension SwipeView {
    /// Leaves the first card as that finger would. It goes through the same
    /// steps as a real drag, so what shows is what a real one shows.
    func holdForStore() async {
        guard let hold = SandboxStore.hold else { return }
        do {
            // The card and the covers have to be there first.
            try await Task.sleep(for: .seconds(1.5))
        } catch {
            return // The deck closed.
        }
        cardOffset = CGSize(width: hold.distance * panelEdge.sign, height: 0)
        let layout = panelLayout
        let finger = CGPoint(x: layout.container.midX + layout.container.width * 0.14, y: (CGFloat(hold.row) - 0.4) * layout.rowHeight)
        fingerLocation = finger
        setTarget(galleryID(at: finger, in: layout), armed: hold.distance > SwipeTuning.panelCommitDistance)
    }
}
#endif
