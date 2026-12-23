#if DEBUG
import Foundation

/// A photo that is already in a gallery: what the suggestion learns from.
nonisolated struct GalleryExample: Sendable {
    struct Place: Sendable {
        let latitude: Double
        let longitude: Double
    }

    let assetIdentifier: String
    let galleryID: UUID
    let takenAt: Date
    let place: Place?
}

/// How alike the photo on the card and one gallery photo look (Vision's
/// feature-print distance: 0 is the same picture, over ~1 is unrelated).
nonisolated struct LookDistance: Sendable {
    let galleryID: UUID
    let distance: Double
}

/// Works out which gallery a photo most likely belongs to. Only maths: no
/// Photos, no Vision, no screen, so it can be tested on the Mac.
///
/// Three clues, each 0…1 per gallery:
/// - **time**: photos taken close together tend to go to the same gallery.
/// - **place**: so do photos taken in the same spot.
/// - **look**: so do photos that look alike.
///
/// Each clue asks two things: how close is this gallery's closest photo
/// (strength), and how many of the closest photos are this gallery's (share).
/// A clue is strong only when both are, so ten galleries with photos taken at
/// home don't all light up for one more photo taken at home.
///
/// Debug only until the numbers from the device session say it's good enough
/// (`GallerySuggestionSpike`).
nonisolated enum GallerySuggester {

    struct Score: Sendable {
        let galleryID: UUID
        let time: Double
        let place: Double
        let look: Double
        let total: Double
        /// Distance to this gallery's most similar photo (nil: none compared).
        let closestLook: Double?
    }

    // Provisional: the spike's `[suggest-raw]` lines hold every clue, so these
    // can be tuned on the Mac without another device session.
    static let timeWeight = 0.45
    static let placeWeight = 0.20
    static let lookWeight = 0.35

    /// How many of the closest photos vote, per clue.
    private static let timeNeighbours = 12
    private static let placeNeighbours = 25
    private static let lookNeighbours = 10

    /// The galleries, most likely first. Equal scores keep the given order.
    /// `examples` must not include the photo itself.
    static func rank(
        galleries: [UUID],
        takenAt: Date?,
        place: GalleryExample.Place?,
        examples: [GalleryExample],
        looks: [LookDistance]
    ) -> [Score] {
        var time: [UUID: Double] = [:]
        if let takenAt {
            time = clue(
                examples.map { ($0.galleryID, abs($0.takenAt.timeIntervalSince(takenAt))) },
                neighbours: timeNeighbours,
                closeness: timeCloseness
            )
        }

        var near: [UUID: Double] = [:]
        if let place {
            near = clue(
                examples.compactMap { example in
                    example.place.map { (example.galleryID, metres(from: place, to: $0)) }
                },
                neighbours: placeNeighbours,
                closeness: placeCloseness
            )
        }

        let look = clue(
            looks.map { ($0.galleryID, $0.distance) },
            neighbours: lookNeighbours,
            closeness: lookCloseness
        )

        var closestLook: [UUID: Double] = [:]
        for entry in looks {
            closestLook[entry.galleryID] = min(closestLook[entry.galleryID] ?? .infinity, entry.distance)
        }

        let scores = galleries.map { id in
            let t = time[id] ?? 0, p = near[id] ?? 0, l = look[id] ?? 0
            return Score(
                galleryID: id, time: t, place: p, look: l,
                total: timeWeight * t + placeWeight * p + lookWeight * l,
                closestLook: closestLook[id]
            )
        }
        return scores.enumerated()
            .sorted { ($0.element.total, $1.offset) > ($1.element.total, $0.offset) }
            .map(\.element)
    }

    // MARK: - One clue

    /// Strength × share for each gallery among the closest photos.
    private static func clue(
        _ distances: [(gallery: UUID, distance: Double)],
        neighbours: Int,
        closeness: (Double) -> Double
    ) -> [UUID: Double] {
        let sorted = distances.sorted { $0.distance < $1.distance }
        // Ties with the last neighbour count too: with many photos in the very
        // same spot, which ones came first in the list must not decide.
        let limit = sorted.prefix(neighbours).last?.distance ?? 0
        let closest = sorted.prefix { $0.distance <= limit }
        var sum: [UUID: Double] = [:]
        var strongest: [UUID: Double] = [:]
        for (gallery, distance) in closest {
            let value = closeness(distance)
            sum[gallery, default: 0] += value
            strongest[gallery] = max(strongest[gallery] ?? 0, value)
        }
        let total = sum.values.reduce(0, +)
        guard total > 0 else { return [:] }
        return sum.reduce(into: [:]) { result, entry in
            result[entry.key] = (strongest[entry.key] ?? 0) * entry.value / total
        }
    }

    // MARK: - From a distance to 0…1

    /// Mostly "the same couple of hours", plus a little for "the same trip".
    private static func timeCloseness(_ seconds: Double) -> Double {
        0.7 * exp(-seconds / (2 * 3600)) + 0.3 * exp(-seconds / (2 * 24 * 3600))
    }

    /// Mostly "the same spot", plus a little for "the same town".
    private static func placeCloseness(_ metres: Double) -> Double {
        0.7 * exp(-metres / 300) + 0.3 * exp(-metres / 20_000)
    }

    /// 1 up to a distance of 0.5 (near-identical), 0 from 1.1 (unrelated).
    private static func lookCloseness(_ distance: Double) -> Double {
        min(1, max(0, (1.1 - distance) / 0.6))
    }

    /// Metres between two places. A flat-map approximation: exact enough for
    /// "the same spot", and much cheaper than CoreLocation over thousands of photos.
    static func metres(from a: GalleryExample.Place, to b: GalleryExample.Place) -> Double {
        let metresPerDegree = 111_320.0
        var degreesEast = abs(a.longitude - b.longitude)
        if degreesEast > 180 { degreesEast = 360 - degreesEast }
        let north = (a.latitude - b.latitude) * metresPerDegree
        let east = degreesEast * metresPerDegree * cos((a.latitude + b.latitude) / 2 * .pi / 180)
        return (north * north + east * east).squareRoot()
    }
}
#endif
