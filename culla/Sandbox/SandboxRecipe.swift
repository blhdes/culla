#if CULLA_SANDBOX
import Foundation

/// What the pretend library is made of. The days are fixed, so the robot knows
/// which photo comes first on each one. A photo's identifier is its day's name
/// and its place in it: `playa-03` is the third photo of the beach day.
///
/// The robot has the same names in `CullaUITests/PretendLibrary.swift`.
nonisolated enum SandboxRecipe: String, Codable {
    /// A bit of everything. The one the test app starts with.
    case normal
    /// Twelve albums of 5,000 photos: the first import of someone with years of photos.
    case big
    /// No photos at all.
    case empty
    /// The one of the App Store screenshots, with real photos (`SandboxStore`).
    case store

    func library(now: Date) -> SandboxLibrary.State {
        var maker = Maker()
        switch self {
        case .normal: maker.makeNormal(now: now)
        case .big: maker.makeBig()
        case .empty: break
        case .store: return SandboxStore.library(now: now)
        }
        return SandboxLibrary.State(photos: maker.photos, albums: maker.albums)
    }

    private struct Maker {
        var photos: [String: SandboxLibrary.Photo] = [:]
        var albums: [String: SandboxLibrary.Album] = [:]
        private var nextScene = 0
        private let calendar = Calendar(identifier: .gregorian)

        private func time(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 10, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? .distantPast
        }

        /// Adds photos `step` seconds apart, each with its own landscape, and
        /// returns their identifiers. `change` gives one its own details.
        @discardableResult
        private mutating func add(
            _ name: String, _ count: Int, from start: Date, every step: TimeInterval,
            _ change: (Int, inout SandboxLibrary.Photo) -> Void = { _, _ in }
        ) -> [String] {
            (1...count).map { place in
                let id = "\(name)-\(String(format: count > 99 ? "%04d" : "%02d", place))"
                var photo = SandboxLibrary.Photo(id: id, date: start.addingTimeInterval(Double(place - 1) * step))
                photo.scene = SandboxPicture.clearScenes[nextScene % SandboxPicture.clearScenes.count]
                photo.bytes = 2_000_000 + Int64(place % 7) * 300_000
                nextScene += 1
                change(place, &photo)
                photos[id] = photo
                return id
            }
        }

        private mutating func album(_ id: String, _ title: String, _ photos: [String], smart: Bool = false, readOnly: Bool = false) {
            albums[id] = .init(id: id, title: title, photos: photos, isSmart: smart, canAdd: !smart && !readOnly, canRemove: !smart && !readOnly)
        }

        // MARK: - A bit of everything

        mutating func makeNormal(now: Date) {
            let day: TimeInterval = 86_400, minutes: TimeInterval = 60

            // One photo every five days since 2016, so the calendar has something every month.
            add("suelta", 280, from: time(2016, 1, 4), every: 5 * day) { place, photo in
                photo.isFavorite = place % 12 == 3
                photo.isLandscape = place % 5 == 2
                if place % 30 == 0 { photo.look = .screenshot }
                if place % 30 == 25 { photo.look = .accident }
            }

            // The days the robot works on.
            let playa = add("playa", 12, from: time(2020, 3, 2), every: 5 * minutes)
            add("feria", 60, from: time(2020, 4, 6), every: 2 * minutes)
            // Five shots of one place, seconds apart, and four other photos of that hour.
            let burst = time(2020, 5, 4)
            add("rafaga", 9, from: burst, every: 4 * minutes) { place, photo in
                switch place {
                case 1...5:
                    photo.scene = SandboxPicture.clearScenes[7]
                    photo.shot = place - 1
                    photo.date = burst.addingTimeInterval(Double(place - 1) * 2)
                case 7: photo.look = .document
                case 8: photo.look = .screenshot
                default: photo.look = .plate
                }
            }
            // One of each kind of clutter, between photos that are fine, twice over.
            add("trastos", 16, from: time(2020, 6, 1), every: 3 * minutes) { place, photo in
                let looks: [SandboxPicture.Look?] = [nil, .screenshot, .document, .accident, .smudged, nil, nil, nil]
                photo.look = looks[(place - 1) % 8] ?? .scenery
                photo.isVideo = place % 8 == 7
            }
            // Upright, on its side, and a video of each.
            add("formas", 4, from: time(2020, 7, 6), every: 5 * minutes) { place, photo in
                photo.isLandscape = place % 2 == 0
                photo.isVideo = place > 2
            }
            // Two that iOS won't let an app delete, among two normal ones.
            let prestadas = add("prestada", 4, from: time(2020, 8, 3), every: 5 * minutes) { place, photo in photo.canBeDeleted = place % 2 == 1 }

            // Albums.
            let viaje = add("viaje", 40, from: time(2021, 5, 3), every: 40 * minutes)
            let casa = add("casa", 20, from: time(2021, 9, 6), every: 90 * minutes) { place, photo in photo.isHidden = place > 17 }
            let perro = add("perro", 10, from: time(2021, 10, 4), every: day)
            // Today, and this same day in the last three years.
            let midnight = calendar.startOfDay(for: now)
            add("reciente", 3, from: midnight, every: minutes)
            var pastYears: [String] = []
            for years in 1...3 {
                pastYears += add("hace-\(years)", 1, from: calendar.date(byAdding: .year, value: -years, to: midnight) ?? midnight, every: day)
            }

            album("album-viaje", "Viaje", viaje)
            album("album-casa", "Casa", casa)
            album("album-perro", "Perro", perro + pastYears.prefix(1))
            album("album-largo", "Vacaciones de verano en la casa de la playa", playa)
            album("album-vacio", "Sin fotos", [])
            album("album-compartido", "Compartido", prestadas.filter { photos[$0]?.canBeDeleted == false }, readOnly: true)
            album("album-ordenador", "Del ordenador", Array(viaje.prefix(5)), readOnly: true)
            for name in ["Amigos", "Bici", "Comida", "Deporte", "Flores", "Música", "Nieve", "Obras"] {
                let plain = name.lowercased().folding(options: .diacriticInsensitive, locale: nil)
                let theirs = add(plain, 3, from: time(2022, 2, 7 + albums.count), every: 5 * minutes)
                album("album-\(plain)", name, theirs)
            }
            // Photos gives no title at all for some albums from a computer.
            album("album-sin-titulo", "", Array(viaje.suffix(5)), readOnly: true)
            album("smart-capturas", "Capturas de pantalla", photos.values.filter(\.isScreenshot).map(\.id).sorted(), smart: true)
            album("smart-selfis", "Selfis", Array(perro.prefix(4)), smart: true)
        }

        // MARK: - Years of photos

        /// 5,000 photos that are in all twelve albums: a small library to read,
        /// and 60,000 photos to import.
        mutating func makeBig() {
            let all = add("archivo", 5_000, from: time(2017, 1, 2), every: 14 * 3_600)
            for number in 1...12 { album(String(format: "album-%02d", number), String(format: "Archivo %02d", number), all) }
        }
    }
}
#endif
