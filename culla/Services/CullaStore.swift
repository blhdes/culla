import Foundation
import SwiftData

/// The shape of Culla's data as of version 3.5.0.
///
/// To change a model later: copy the old models in here, add a `CullaSchemaV2`
/// with the new ones, list both in `CullaMigrationPlan` and add the stage that
/// goes from one to the other. A new property needs a default value; without
/// one, the data of everyone who updates can't be opened.
nonisolated enum CullaSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [Gallery.self, SortedPhoto.self, DismissedPhoto.self, DailyStats.self]
    }
}

nonisolated enum CullaMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [CullaSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// Opens the file with Culla's galleries, trash and stats.
enum CullaStore {
    /// Nil when it can't be opened (damaged, or made by a newer version). The
    /// file is left as it is, so nothing is lost and a retry or an update can
    /// still open it.
    static func open() -> ModelContainer? {
        do {
            return try ModelContainer(
                for: Schema(versionedSchema: CullaSchemaV1.self),
                migrationPlan: CullaMigrationPlan.self
            )
        } catch {
            print("culla: Failed to open the data: \(error)")
            return nil
        }
    }
}
