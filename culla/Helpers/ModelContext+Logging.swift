import Foundation
import SwiftData

/// Database calls whose failure the screen can live with, but that must not
/// fail in silence: the reason always reaches the console.
nonisolated extension ModelContext {

    /// `what` ends the sentence "Couldn't save …".
    func saveOrLog(_ what: String) {
        do {
            try save()
        } catch {
            print("culla: Couldn't save \(what): \(error)")
        }
    }

    /// Empty when it fails. `what` ends the sentence "Couldn't read …".
    func fetchOrLog<T: PersistentModel>(_ descriptor: FetchDescriptor<T>, _ what: String) -> [T] {
        do {
            return try fetch(descriptor)
        } catch {
            print("culla: Couldn't read \(what): \(error)")
            return []
        }
    }
}
