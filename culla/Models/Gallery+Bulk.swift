import Foundation
import SwiftData

/// Adding or deleting a gallery's photo records all at once.
///
/// Linking or deleting them one by one makes SwiftData go through the gallery's
/// whole list each time, so the time grows with the square of its size: a
/// gallery of 5,000 photos took over 5 s to delete, with the screen frozen.
/// Handing over the whole list once takes a fraction of a second.
nonisolated extension Gallery {

    /// Links records already inserted in the gallery's context. Doesn't save.
    func link(_ records: [SortedPhoto]) {
        guard !records.isEmpty else { return }
        sortedPhotos.append(contentsOf: records)
    }

    /// Adds photos that came from the gallery's iPhone album. Doesn't save.
    func addImported(_ identifiers: [String], in context: ModelContext) {
        let records = identifiers.map { identifier in
            let record = SortedPhoto(assetIdentifier: identifier, isImported: true)
            context.insert(record)
            return record
        }
        link(records)
    }

    /// Deletes the gallery and its records. Doesn't save.
    func deleteWithRecords(from context: ModelContext) {
        let records = sortedPhotos
        sortedPhotos = []
        records.forEach { context.delete($0) }
        context.delete(self)
    }
}
