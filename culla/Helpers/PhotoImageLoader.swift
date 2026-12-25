import SwiftUI

@Observable
final class PhotoImageLoader {
    var image: UIImage?
    var isLoading = false
    /// True once a load attempt has started, even if it returned nil.
    /// Used to distinguish "still pending" from "finished with no image".
    var loadAttempted = false
    /// The last attempt found no image. Stays on while another one is made,
    /// so the notice on screen doesn't blink.
    private(set) var hasFailed = false

    private let service: PhotoLibraryService
    private let assetIdentifier: String
    private let targetSize: CGSize
    /// Shows a small copy until the good one arrives. For grids: on a card it would look blurry.
    private let showsPreview: Bool

    init(service: PhotoLibraryService, assetIdentifier: String, targetSize: CGSize, showsPreview: Bool = false) {
        self.service = service
        self.assetIdentifier = assetIdentifier
        self.targetSize = targetSize
        self.showsPreview = showsPreview
    }

    @MainActor
    func load() async {
        guard image == nil, !isLoading else { return }
        isLoading = true
        loadAttempted = true
        image = await service.loadImage(
            for: assetIdentifier,
            targetSize: targetSize,
            onPreview: showsPreview ? { [weak self] in self?.image = $0 } : nil
        )
        hasFailed = image == nil
        isLoading = false
    }
}
