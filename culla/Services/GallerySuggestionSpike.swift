#if DEBUG
import Photos
import SwiftData
import UIKit
import Vision

/// Gallery suggestion, step 1 (Debug only, nothing here ships, nothing shows
/// on screen).
///
/// For each swipe card it works out which gallery Culla *would* suggest
/// (`GallerySuggester`), waits for his swipe, and logs whether it was right:
/// `[suggest] #7 → "Lisboa" 0.62 · time 0.80 place 0.40 look 0.55 · ready 0.09 s`
/// `[suggest] #7 sorted into "Lisboa" ✓`.
///
/// When a deck closes it also runs a **backtest**, once per launch: it takes
/// photos already in his galleries and guesses each one from the photos taken
/// before it only, as if he were sorting in date order. That gives a number
/// from hundreds of photos without swiping them.
///
/// Both end in a summary that compares the suggestion with two lazy guesses
/// ("the same gallery as last time", "the fullest gallery"). If it can't beat
/// those, it isn't worth building. The `[suggest-raw]` lines keep every clue
/// for every gallery, to tune the weights on the Mac.
///
/// Delete this file, `GallerySuggester`, the flag and the calls in
/// `SwipeViewModel` and `SwipeView` if the answer is no.
final class GallerySuggestionSpike {

    static let shared = GallerySuggestionSpike()

    enum Decision {
        case sorted(UUID)
        case dismissed
        case skipped
    }

    private struct Card {
        let number: Int
        var ranked: [GallerySuggester.Score]?
        /// The gallery he had last sorted into when this card came up.
        var last: UUID?
        var readySeconds = 0.0
        var decision: Decision?
    }

    /// One guess with its right answer, for the summaries.
    private nonisolated struct Outcome: Sendable {
        let ranked: [GallerySuggester.Score]
        let truth: Set<UUID>
        let last: UUID?
        let fullest: UUID?
    }

    private nonisolated struct PanelGallery: Sendable {
        let id: UUID
        let name: String
    }

    /// A photo's date, place and kind, read from Photos.
    private nonisolated struct PhotoFacts: Sendable {
        let takenAt: Date
        let place: GalleryExample.Place?
        let isImage: Bool
    }

    /// Photos per gallery whose look is learned: half the newest, half spread
    /// over the gallery's whole life.
    private nonisolated static let looksPerGallery = 24
    private nonisolated static let concurrentPrints = 4
    private static let summaryEvery = 25
    private static let backtestSize = 300

    private var panel: [PanelGallery] = []
    private var examples: [GalleryExample] = []
    /// The photos each gallery's look is compared with.
    private var lookExamples: [GalleryExample] = []
    private var prints: [String: FeaturePrintObservation] = [:]
    private var preparing: Task<Void, Never>?

    private var cards: [String: Card] = [:]
    private var shownCount = 0
    private var summarizedCount = 0
    private var lastSorted: [UUID] = []
    private var backtestStarted = false

    private init() {}

    // MARK: - Hooks

    /// The deck opened, or its galleries changed: learn what's in them.
    func prepare(galleries: [Gallery], container: ModelContainer) {
        guard DebugFlags.logGallerySuggestions else { return }
        let panel = galleries.map { PanelGallery(id: $0.id, name: $0.name) }
        self.panel = panel
        preparing?.cancel()
        preparing = Task { await learn(panel, container: container) }
    }

    func cardShown(_ identifier: String) {
        guard DebugFlags.logGallerySuggestions else { return }
        // Undo clears the decision first, so its card keeps its first guess.
        if let card = cards[identifier], card.decision == nil { return }
        shownCount += 1
        cards[identifier] = Card(number: shownCount, last: lastSorted.last)
        let shownAt = Date()
        Task { await guess(identifier, shownAt: shownAt) }
    }

    func record(_ decision: Decision, for identifier: String) {
        guard DebugFlags.logGallerySuggestions, cards[identifier] != nil else { return }
        cards[identifier]?.decision = decision
        if case .sorted(let gallery) = decision {
            lastSorted.append(gallery)
            remember(identifier, in: gallery)
        }
        reportIfComplete(identifier)
    }

    func undo(_ identifier: String) {
        guard DebugFlags.logGallerySuggestions, let card = cards[identifier], let decision = card.decision else { return }
        cards[identifier]?.decision = nil
        if case .sorted(let gallery) = decision {
            if lastSorted.last == gallery { lastSorted.removeLast() }
            examples.removeAll { $0.assetIdentifier == identifier && $0.galleryID == gallery }
            lookExamples.removeAll { $0.assetIdentifier == identifier && $0.galleryID == gallery }
        }
        print("[suggest] #\(card.number) undone")
    }

    /// The deck closed: print where things stand and run the backtest.
    func deckClosed() {
        guard DebugFlags.logGallerySuggestions else { return }
        printLiveSummary()
        guard !backtestStarted, !panel.isEmpty else { return }
        backtestStarted = true
        Task(priority: .utility) { await backtest() }
    }

    // MARK: - Learning

    private func learn(_ panel: [PanelGallery], container: ModelContainer) async {
        let started = Date()
        let learned = await Self.loadExamples(for: panel, container: container)
        guard !Task.isCancelled else { return }
        examples = learned.examples
        lookExamples = learned.looks
        print("[suggest] \(learned.examples.count) photos in \(panel.count) galleries read in \(Self.format(Date().timeIntervalSince(started))) s")

        // The looks arrive later. Cards shown before that go without that clue.
        let missing = Array(Set(learned.looks.map(\.assetIdentifier)).subtracting(prints.keys))
        guard !missing.isEmpty else { return }
        Task(priority: .utility) {
            let printStart = Date()
            let made = await Self.fingerprints(of: missing)
            prints.merge(made) { current, _ in current }
            print("[suggest] looks of \(made.count) of \(missing.count) photos learned in \(Self.format(Date().timeIntervalSince(printStart))) s (the rest are only in iCloud)")
        }
    }

    /// A photo he just sorted counts from the next card on.
    private func remember(_ identifier: String, in gallery: UUID) {
        guard let facts = Self.facts(for: [identifier])[identifier] else { return }
        examples.removeAll { $0.assetIdentifier == identifier && $0.galleryID == gallery }
        let example = GalleryExample(
            assetIdentifier: identifier, galleryID: gallery, takenAt: facts.takenAt, place: facts.place
        )
        examples.append(example)
        lookExamples.append(example)
    }

    @concurrent
    private nonisolated static func loadExamples(
        for panel: [PanelGallery],
        container: ModelContainer
    ) async -> (examples: [GalleryExample], looks: [GalleryExample]) {
        let wanted = Set(panel.map(\.id))
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<SortedPhoto>()
        descriptor.relationshipKeyPathsForPrefetching = [\.gallery]

        var galleriesByPhoto: [String: Set<UUID>] = [:]
        do {
            for record in try context.fetch(descriptor) {
                guard let id = record.gallery?.id, wanted.contains(id) else { continue }
                galleriesByPhoto[record.assetIdentifier, default: []].insert(id)
            }
        } catch {
            print("[suggest] couldn't read the galleries' photos: \(error)")
            return ([], [])
        }

        var examples: [GalleryExample] = []
        var images: [UUID: [GalleryExample]] = [:]
        for (identifier, facts) in facts(for: Array(galleriesByPhoto.keys)) {
            for gallery in galleriesByPhoto[identifier] ?? [] {
                let example = GalleryExample(
                    assetIdentifier: identifier, galleryID: gallery, takenAt: facts.takenAt, place: facts.place
                )
                examples.append(example)
                if facts.isImage { images[gallery, default: []].append(example) }
            }
        }

        let half = looksPerGallery / 2
        let looks = images.values.flatMap { photos -> [GalleryExample] in
            let newestFirst = photos.sorted { $0.takenAt > $1.takenAt }
            return newestFirst.prefix(half) + spread(Array(newestFirst.dropFirst(half)), count: half)
        }
        return (examples, looks)
    }

    private nonisolated static func facts(for identifiers: [String]) -> [String: PhotoFacts] {
        var facts: [String: PhotoFacts] = [:]
        PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: PhotoLibraryService.lookupOptions())
            .enumerateObjects { asset, _, _ in
                guard let takenAt = asset.creationDate else { return }
                facts[asset.localIdentifier] = PhotoFacts(
                    takenAt: takenAt,
                    place: asset.location.map {
                        .init(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
                    },
                    isImage: asset.mediaType == .image
                )
            }
        return facts
    }

    /// `count` items spread evenly over the list.
    private nonisolated static func spread<T>(_ items: [T], count: Int) -> [T] {
        guard items.count > count else { return items }
        return (0..<count).map { items[$0 * items.count / count] }
    }

    // MARK: - Guessing one card

    private func guess(_ identifier: String, shownAt: Date) async {
        await preparing?.value
        guard !panel.isEmpty, let facts = Self.facts(for: [identifier])[identifier] else {
            cards[identifier] = nil
            return
        }
        if prints[identifier] == nil {
            prints[identifier] = await Self.fingerprint(of: identifier, fromICloud: true)
        }

        let ranked = await Self.rank(
            identifier, facts: facts, panel: panel,
            examples: examples, lookExamples: lookExamples, prints: prints, onlyEarlier: false
        )
        cards[identifier]?.ranked = ranked
        cards[identifier]?.readySeconds = Date().timeIntervalSince(shownAt)
        if let card = cards[identifier], let best = ranked.first {
            print("[suggest] #\(card.number) → \(name(best.galleryID)) \(Self.format(best.total)) · time \(Self.format(best.time)) place \(Self.format(best.place)) look \(Self.format(best.look)) · ready \(Self.format(card.readySeconds)) s")
        }
        reportIfComplete(identifier)
    }

    /// `onlyEarlier`: learn only from photos taken before this one, as when
    /// sorting in date order (for the backtest).
    @concurrent
    private nonisolated static func rank(
        _ identifier: String,
        facts: PhotoFacts,
        panel: [PanelGallery],
        examples: [GalleryExample],
        lookExamples: [GalleryExample],
        prints: [String: FeaturePrintObservation],
        onlyEarlier: Bool
    ) async -> [GallerySuggester.Score] {
        // Never the photo itself: it may already be in a gallery (imports).
        func counts(_ example: GalleryExample) -> Bool {
            example.assetIdentifier != identifier && (!onlyEarlier || example.takenAt < facts.takenAt)
        }

        var looks: [LookDistance] = []
        if let own = prints[identifier] {
            for example in lookExamples where counts(example) {
                guard let other = prints[example.assetIdentifier] else { continue }
                do {
                    looks.append(LookDistance(galleryID: example.galleryID, distance: try own.distance(to: other)))
                } catch {
                    print("[suggest] distance failed for \(identifier): \(error)")
                }
            }
        }
        return GallerySuggester.rank(
            galleries: panel.map(\.id),
            takenAt: facts.takenAt,
            place: facts.place,
            examples: examples.filter(counts),
            looks: looks
        )
    }

    // MARK: - Fingerprints

    @concurrent
    private nonisolated static func fingerprints(of identifiers: [String]) async -> [String: FeaturePrintObservation] {
        var results: [String: FeaturePrintObservation] = [:]
        var pending = identifiers.makeIterator()
        await withTaskGroup(of: (String, FeaturePrintObservation?).self) { group in
            for _ in 0..<concurrentPrints {
                guard let next = pending.next() else { break }
                group.addTask { (next, await fingerprint(of: next, fromICloud: false)) }
            }
            for await (identifier, made) in group {
                if let made { results[identifier] = made }
                if let next = pending.next() {
                    group.addTask { (next, await fingerprint(of: next, fromICloud: false)) }
                }
            }
        }
        return results
    }

    /// `fromICloud: false` skips photos that aren't on the phone, so learning
    /// a gallery never downloads it.
    @concurrent
    private nonisolated static func fingerprint(of identifier: String, fromICloud: Bool) async -> FeaturePrintObservation? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: PhotoLibraryService.lookupOptions()).firstObject,
              let image = await thumbnail(of: asset, fromICloud: fromICloud) else { return nil }
        var request = GenerateImageFeaturePrintRequest()
        request.cropAndScaleAction = .scaleToFill   // same as Duplicate Sweep
        do {
            return try await request.perform(on: image)
        } catch {
            print("[suggest] fingerprint failed for \(identifier): \(error)")
            return nil
        }
    }

    @concurrent
    private nonisolated static func thumbnail(of asset: PHAsset, fromICloud: Bool) async -> CGImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = fromICloud
        options.resizeMode = .fast
        // The default manager, not the deck's caching one (see `PhotoQualityService`).
        return await withCheckedContinuation { continuation in
            var resumed = false
            PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: 300, height: 300), contentMode: .aspectFit, options: options
            ) { image, info in
                guard !resumed else { return }
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                resumed = true
                continuation.resume(returning: image?.cgImage)
            }
        }
    }

    // MARK: - Right or wrong

    private func reportIfComplete(_ identifier: String) {
        guard let card = cards[identifier], let ranked = card.ranked, let decision = card.decision else { return }
        let suggestion = ranked.first.map { "\(name($0.galleryID)) \(Self.format($0.total))" } ?? "nothing"
        switch decision {
        case .sorted(let gallery):
            let position = (ranked.firstIndex { $0.galleryID == gallery } ?? ranked.count) + 1
            print("[suggest] #\(card.number) sorted into \(name(gallery)) " + (position == 1 ? "✓" : "✗ (it was guess \(position), first was \(suggestion))"))
            print(Self.rawLine("live #\(card.number)", outcome(for: card, truth: [gallery], ranked: ranked), panel: panel))
            summarizeIfDue()
        case .dismissed, .skipped:
            print("[suggest] #\(card.number) not sorted (first guess was \(suggestion))")
        }
    }

    private func outcome(for card: Card, truth: Set<UUID>, ranked: [GallerySuggester.Score]) -> Outcome {
        Outcome(ranked: ranked, truth: truth, last: card.last, fullest: Self.fullest(in: examples))
    }

    private nonisolated static func fullest(in examples: [GalleryExample]) -> UUID? {
        var counts: [UUID: Int] = [:]
        for example in examples { counts[example.galleryID, default: 0] += 1 }
        return counts.max { $0.value < $1.value }?.key
    }

    // MARK: - Backtest

    private func backtest() async {
        let started = Date()
        let panel = panel, examples = examples, lookExamples = lookExamples

        var galleriesByPhoto: [String: Set<UUID>] = [:]
        for example in examples { galleriesByPhoto[example.assetIdentifier, default: []].insert(example.galleryID) }
        let usedGalleries = Set(examples.map(\.galleryID))
        guard usedGalleries.count >= 2, galleriesByPhoto.count >= 50 else {
            print("[suggest] backtest skipped: it needs 2 galleries and 50 photos (there are \(usedGalleries.count) and \(galleriesByPhoto.count))")
            return
        }

        let oldestFirst = examples.sorted { $0.takenAt < $1.takenAt }
        var seen = Set<String>()
        let order = oldestFirst.map(\.assetIdentifier).filter { seen.insert($0).inserted }
        // The first few have nothing before them to learn from.
        let targets = Self.spread(Array(order.dropFirst(20)), count: Self.backtestSize)
        print("[suggest] backtest started: \(targets.count) photos already in galleries. Leave Culla open for a minute.")

        let missing = targets.filter { prints[$0] == nil }
        prints.merge(await Self.fingerprints(of: missing)) { current, _ in current }

        let outcomes = await Self.replay(
            targets, panel: panel, examples: oldestFirst, lookExamples: lookExamples,
            prints: prints, truth: galleriesByPhoto
        )
        for (index, outcome) in outcomes.enumerated() {
            print(Self.rawLine("back #\(index + 1)", outcome, panel: panel))
        }
        printSummary("backtest summary, \(outcomes.count) photos, \(Self.format(Date().timeIntervalSince(started))) s", sorted: outcomes, others: [])
    }

    /// Guesses each target from the photos taken before it. `examples` is oldest first.
    @concurrent
    private nonisolated static func replay(
        _ targets: [String],
        panel: [PanelGallery],
        examples: [GalleryExample],
        lookExamples: [GalleryExample],
        prints: [String: FeaturePrintObservation],
        truth: [String: Set<UUID>]
    ) async -> [Outcome] {
        let factsByPhoto = facts(for: targets)
        var outcomes: [Outcome] = []
        for target in targets {
            guard let facts = factsByPhoto[target] else { continue }
            let ranked = await rank(
                target, facts: facts, panel: panel, examples: examples,
                lookExamples: lookExamples, prints: prints, onlyEarlier: true
            )
            let earlier = examples.filter { $0.takenAt < facts.takenAt && $0.assetIdentifier != target }
            outcomes.append(Outcome(
                ranked: ranked, truth: truth[target] ?? [],
                last: earlier.last?.galleryID, fullest: fullest(in: earlier)
            ))
        }
        return outcomes
    }

    // MARK: - Summaries

    private func summarizeIfDue() {
        let sortedCount = liveOutcomes().sorted.count
        guard sortedCount >= summarizedCount + Self.summaryEvery else { return }
        summarizedCount = sortedCount
        printLiveSummary()
    }

    private func liveOutcomes() -> (sorted: [Outcome], others: [[GallerySuggester.Score]]) {
        var sorted: [Outcome] = []
        var others: [[GallerySuggester.Score]] = []
        for card in cards.values {
            guard let ranked = card.ranked, let decision = card.decision else { continue }
            if case .sorted(let gallery) = decision {
                sorted.append(outcome(for: card, truth: [gallery], ranked: ranked))
            } else {
                others.append(ranked)
            }
        }
        return (sorted, others)
    }

    private func printLiveSummary() {
        let live = liveOutcomes()
        guard !live.sorted.isEmpty else { return }
        printSummary("live summary, \(live.sorted.count) sorted, \(live.others.count) dismissed or skipped", sorted: live.sorted, others: live.others)
        let ready = cards.values.filter { $0.ranked != nil }.map(\.readySeconds).sorted()
        if let slowest = ready.last {
            print("[suggest] ready after the card shows: median \(Self.format(ready[ready.count / 2])) s, max \(Self.format(slowest)) s")
        }
    }

    private func printSummary(_ title: String, sorted: [Outcome], others: [[GallerySuggester.Score]]) {
        guard !sorted.isEmpty else {
            print("[suggest] ── \(title) ── nothing to compare")
            return
        }
        func share(_ isRight: (Outcome) -> Bool) -> String { Self.percent(sorted.count(where: isRight), of: sorted.count) }
        func isIn(_ outcome: Outcome, _ gallery: UUID?) -> Bool { gallery.map(outcome.truth.contains) ?? false }
        /// Right when this clue alone points at a gallery he chose.
        func alone(_ clue: KeyPath<GallerySuggester.Score, Double>) -> String {
            share { outcome in
                guard let best = outcome.ranked.max(by: { $0[keyPath: clue] < $1[keyPath: clue] }),
                      best[keyPath: clue] > 0 else { return false }
                return isIn(outcome, best.galleryID)
            }
        }

        print("[suggest] ── \(title), \(panel.count) galleries ──")
        print("[suggest] first guess right \(share { isIn($0, $0.ranked.first?.galleryID) }) · in the first 3 \(share { outcome in outcome.ranked.prefix(3).contains { isIn(outcome, $0.galleryID) } })")
        print("[suggest] to beat: same as last time \(share { isIn($0, $0.last) }) · fullest gallery \(share { isIn($0, $0.fullest) })")
        print("[suggest] one clue alone: time \(alone(\.time)) · place \(alone(\.place)) · look \(alone(\.look))")
        for cutoff in [0.1, 0.2, 0.3, 0.4, 0.5] {
            let shown = sorted.filter { ($0.ranked.first?.total ?? 0) >= cutoff }
            let right = shown.count { isIn($0, $0.ranked.first?.galleryID) }
            var line = "[suggest] only from \(Self.format(cutoff)) up: shows on \(Self.percent(shown.count, of: sorted.count)), right \(Self.percent(right, of: shown.count))"
            if !others.isEmpty {
                line += " · also shows on \(Self.percent(others.count { ($0.first?.total ?? 0) >= cutoff }, of: others.count)) of the ones not sorted"
            }
            print(line)
        }
    }

    // MARK: - Formatting

    private func name(_ id: UUID) -> String {
        "\"\(panel.first { $0.id == id }?.name ?? "?")\""
    }

    /// `[suggest-raw] back #12 truth=2 last=2 full=0 t=0.80,0.00 p=… l=… d=…`:
    /// galleries by their position in the panel, one value each. `d` is the
    /// distance to the most similar photo, to check the look scale.
    private nonisolated static func rawLine(_ head: String, _ outcome: Outcome, panel: [PanelGallery]) -> String {
        func position(_ id: UUID?) -> String {
            id.flatMap { id in panel.firstIndex { $0.id == id } }.map(String.init) ?? "-"
        }
        let byGallery = Dictionary(outcome.ranked.map { ($0.galleryID, $0) }, uniquingKeysWith: { first, _ in first })
        func values(_ clue: KeyPath<GallerySuggester.Score, Double>) -> String {
            panel.map { format(byGallery[$0.id]?[keyPath: clue] ?? 0) }.joined(separator: ",")
        }
        let looks = panel.map { byGallery[$0.id]?.closestLook.map(format) ?? "-" }.joined(separator: ",")
        let truth = outcome.truth.map(position).sorted().joined(separator: ",")
        return "[suggest-raw] \(head) truth=\(truth) last=\(position(outcome.last)) full=\(position(outcome.fullest)) t=\(values(\.time)) p=\(values(\.place)) l=\(values(\.look)) d=\(looks)"
    }

    private nonisolated static func format(_ value: Double) -> String { String(format: "%.2f", value) }

    private nonisolated static func percent(_ part: Int, of whole: Int) -> String {
        whole > 0 ? "\(Int((Double(part) / Double(whole) * 100).rounded())) %" : "—"
    }
}
#endif
