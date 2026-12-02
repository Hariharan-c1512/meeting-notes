import Foundation

// MARK: - Action Item Entry

/// Pairs an ActionItem with its parent Meeting for cross-meeting filtering and navigation.
struct ActionItemEntry: Identifiable, Equatable {
    // MARK: - Properties

    let meeting: Meeting
    let item: ActionItem

    // MARK: - Identifiable

    var id: UUID { item.id }
}
