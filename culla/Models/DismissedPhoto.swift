import Foundation
import SwiftData

/// `nonisolated` so the background `MissingPhotoCleaner` can read and delete records.
/// Without it, the app's main-thread default would tie this type to the screen.
@Model
nonisolated final class DismissedPhoto {
    var id: UUID
    var assetIdentifier: String
    var dismissedAt: Date

    init(assetIdentifier: String) {
        self.id = UUID()
        self.assetIdentifier = assetIdentifier
        self.dismissedAt = .now
    }

    /// Takes photos out of the trash. They stay in the library.
    @MainActor
    static func recover(_ identifiers: Set<String>, in context: ModelContext) {
        let wanted = Array(identifiers)
        let records = context.fetchOrLog(FetchDescriptor<DismissedPhoto>(
            predicate: #Predicate { wanted.contains($0.assetIdentifier) }
        ), "the photos to recover")
        records.forEach { context.delete($0) }
        context.saveOrLog("the recovered photos")
    }
}
