import Foundation
import SwiftData

/// Additive local shopping/context state; inventory truth remains in TrackedItem.
/// New-entity disk migration must pass on Mac before release; no destructive fallback is provided.
@Model
final class HouseholdWorkspace {
    @Attribute(.unique) var id: String
    var payload: Data
    init(payload: Data) { id = "household-v1"; self.payload = payload }
}
struct HouseholdBatchRecord: Codable {
    var version: Int = 1
    var changes: [ItemChange]
    var workspaceBefore: Data?
    var workspaceAfter: Data
}
