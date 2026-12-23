import Foundation

/// Switches for short-lived spikes. Every flag is `false` in Release builds,
/// and the code behind it sits in `#if DEBUG`, so none of it ships.
nonisolated enum DebugFlags {
    #if DEBUG
    /// Part V0 of the iOS 27 kits plan: for each duplicate scan, also run the
    /// old `VNGenerateImageFeaturePrintRequest` on the same thumbnails and log
    /// both distances (`[dupes] old=0.41 new=0.41`). Remove once the device
    /// session confirms the two match.
    static let logDuplicateDistances = true
    /// Part Q0: score every swipe card with Vision's aesthetics and
    /// lens-smudge requests, log what he did with it, and print a summary
    /// every 30 photos (`[quality]`). Remove once Q1 picks the thresholds.
    static let logPhotoQuality = true
    /// Part H0: run MediaIntelligence's highlight and key-frame analysis on
    /// every video card and log the times (`[video]`). Remove once H1 is decided.
    static let logVideoHighlights = true
    /// Gallery suggestion, step 1: guess each card's gallery in silence and
    /// log whether he chose the same one (`[suggest]`). Nothing shows on
    /// screen. Remove once the device session says whether to build it.
    static let logGallerySuggestions = true
    #else
    static let logDuplicateDistances = false
    static let logPhotoQuality = false
    static let logVideoHighlights = false
    static let logGallerySuggestions = false
    #endif
}
