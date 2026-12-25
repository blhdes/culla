import Foundation

/// The label a swipe card can carry when its photo looks like clutter
/// (Part Q of the iOS 27 kits plan). A photo shows at most one: the first
/// case below that applies.
nonisolated enum ClutterFlag: String, Sendable {
    case screenshot
    case document
    case dirtyLens
    case lowQuality

    /// The Settings switch. On by default.
    static let settingKey = "showsClutterChip"

    // Set with the scores of 63 real photos (2026-12-25).

    /// A photo Vision scores from here up is never clutter, even if it also
    /// takes it for a document or sees a smudge: in real photos that caught
    /// sharp ones worth keeping. The photos dismissed by hand as documents
    /// were all below.
    static let goodFrom: Float = 0.35
    /// Vision's overall score (−1…1) below this counts as a low-quality shot.
    static let lowQualityBelow: Float = -0.3
    /// Lens-smudge confidence (0…1) from this up counts as a dirty lens.
    static let dirtyLensFrom: Float = 0.8

    /// The one flag to show, or nil for a photo that looks fine.
    /// Screenshots are known exactly from Photos, so they need no scores.
    static func strongest(isScreenshot: Bool, quality: PhotoQuality?) -> ClutterFlag? {
        if isScreenshot { return .screenshot }
        guard let quality, quality.score < goodFrom else { return nil }
        if quality.isUtility { return .document }
        if let smudge = quality.smudge, smudge >= dirtyLensFrom { return .dirtyLens }
        if quality.score < lowQualityBelow { return .lowQuality }
        return nil
    }

    var systemImage: String {
        switch self {
        case .screenshot: "camera.viewfinder"
        case .document: "doc.text.viewfinder"
        case .dirtyLens: "hand.raised.fingers.spread"
        case .lowQuality: "camera.aperture"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .screenshot:
            LocalizedStringResource("Screenshot", comment: "Clutter chip on a swipe card: the photo is a screenshot.")
        case .document:
            LocalizedStringResource("Document", comment: "Clutter chip on a swipe card: a photo of a receipt, document or whiteboard.")
        case .dirtyLens:
            LocalizedStringResource("Dirty lens", comment: "Clutter chip on a swipe card: the camera lens was smudged when the photo was taken.")
        case .lowQuality:
            LocalizedStringResource("Low quality", comment: "Clutter chip on a swipe card: the photo is blurry, badly exposed or badly framed.")
        }
    }
}
