import Foundation

// MARK: - Action Item Filter

/// Filter options for viewing action items across all meetings.
enum ActionItemFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case open = "Open"
    case overdue = "Overdue"
    case done = "Done"

    // MARK: - Identifiable

    var id: String { rawValue }
}
