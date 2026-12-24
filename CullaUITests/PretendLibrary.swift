//
//  PretendLibrary.swift
//  CullaUITests
//

import Foundation

/// What the robot knows about the pretend library. The same names and days as
/// `culla/Sandbox/SandboxRecipe.swift`.
enum Pretend {
    /// One photo every five days since 4 January 2016, 280 in all. Each one has
    /// its own date, so the date under the card says which one is up.
    static func loose(_ place: Int) -> String { String(format: "suelta-%04d", place) }
    static func looseDate(_ place: Int) -> Date { day(2016, 1, 4).addingTimeInterval(Double(place - 1) * 5 * 86_400) }
    /// Every twelfth one is a favorite, from the third.
    static func isLooseFavorite(_ place: Int) -> Bool { place % 12 == 3 }
    static let looseDay = "2016-01-04"

    /// The second photo of a day: `photo("playa", 2)`.
    static func photo(_ day: String, _ place: Int) -> String { String(format: "\(day)-%02d", place) }

    /// 12 photos of one day, all in the album `long`.
    static let beachDay = "2020-03-02"
    /// 60 photos of one day.
    static let fairDay = "2020-04-06"
    /// Every kind of clutter, twice, among photos that are fine: 16 in all.
    static let clutterDay = "2020-06-01"
    /// Upright, on its side, and a video of each.
    static let shapesDay = "2020-07-06"
    /// The second and the fourth can't be deleted, like the ones in a shared album.
    static let sharedDay = "2020-08-03"

    struct Album {
        let id: String, name: String, count: Int
    }
    static let trip = Album(id: "album-viaje", name: "Viaje", count: 40)
    /// 20 photos, but the last three are hidden.
    static let home = Album(id: "album-casa", name: "Casa", count: 17)
    /// One of its photos is from this same day last year.
    static let dog = Album(id: "album-perro", name: "Perro", count: 11)
    static let long = Album(id: "album-largo", name: "Vacaciones de verano en la casa de la playa", count: 12)
    static let empty = Album(id: "album-vacio", name: "Sin fotos", count: 0)
    static let small = [
        ("amigos", "Amigos"), ("bici", "Bici"), ("comida", "Comida"), ("deporte", "Deporte"),
        ("flores", "Flores"), ("musica", "Música"), ("nieve", "Nieve"), ("obras", "Obras"),
    ].map { Album(id: "album-\($0.0)", name: $0.1, count: 3) }
    /// Ten galleries, the most the panel takes.
    static let ten = [trip, home, dog, long] + small.prefix(6)

    /// Albums an app can't add to: iOS fills them, or they're shared or synced.
    static let notForImport = ["Capturas de pantalla", "Selfis", "Compartido", "Del ordenador"]

    static func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 10) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .distantPast
    }
}

/// The line the test app keeps up to date for the robot (`SandboxScreen`).
struct PretendState: Decodable {
    struct Library: Decodable {
        struct Album: Decodable {
            let name: String, id: String, count: Int
            /// The first forty.
            let photos: [String]
        }
        let photos: Int
        /// Times iOS would have asked before deleting.
        let questions: Int
        let access: Int
        let albums: [Album]
        let favorites: [String]
        let deleted: [String]

        func album(_ id: String) -> Album? { albums.first { $0.id == id } }
        func albums(named name: String) -> [Album] { albums.filter { $0.name == name } }
    }

    struct Senses: Decodable {
        /// The latest messages Culla has said with VoiceOver, and how many in all.
        let said: [String], saidCount: Int
        /// The same with its vibrations.
        let felt: [String], feltCount: Int

        /// The messages since `earlier`.
        func said(since earlier: Senses) -> [String] { Array(said.suffix(max(saidCount - earlier.saidCount, 0))) }
        func felt(since earlier: Senses) -> [String] { Array(felt.suffix(max(feltCount - earlier.feltCount, 0))) }
    }

    let library: Library
    let senses: Senses
}
