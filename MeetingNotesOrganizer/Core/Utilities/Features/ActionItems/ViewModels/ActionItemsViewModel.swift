import Combine
import Foundation

// MARK: - Action Items View Model

/// Aggregates, filters, and updates action items across all recorded meetings.
@MainActor
final class ActionItemsViewModel: ObservableObject {
    // MARK: - Published Properties

    @Published private(set) var meetings: [Meeting] = []
    @Published var searchText = ""
    @Published var selectedFilter: ActionItemFilter = .all

    // MARK: - Dependencies

    private let store: MeetingStore

    // MARK: - Initialization

    /// Initializes ActionItemsViewModel and subscribes to MeetingStore updates.
    /// - Parameter store: Shared meeting data store.
    init(store: MeetingStore) {
        self.store = store
        store.$meetings.assign(to: &$meetings)
    }

    // MARK: - Filtered Entries

    /// Action items filtered by status/overdue state and search query, ordered by urgency.
    var filteredEntries: [ActionItemEntry] {
        let query = searchText.trimmed

        return meetings
            .flatMap { meeting in
                meeting.actionItems.map { ActionItemEntry(meeting: meeting, item: $0) }
            }
            .filter { entry in
                matchesFilter(entry.item) && matchesSearch(entry, query: query)
            }
            .sorted(by: compareEntries)
    }

    // MARK: - Actions

    /// Updates the status of an action item inside its parent meeting.
    /// - Parameters:
    ///   - entry: The action item entry to update.
    ///   - status: The new status value.
    func updateStatus(of entry: ActionItemEntry, to status: ActionStatus) {
        var updatedMeeting = entry.meeting
        guard let index = updatedMeeting.actionItems.firstIndex(where: { $0.id == entry.item.id }) else {
            return
        }
        updatedMeeting.actionItems[index].status = status
        store.update(updatedMeeting)
    }

    // MARK: - Helpers

    private func matchesFilter(_ item: ActionItem) -> Bool {
        switch selectedFilter {
        case .all:
            return true
        case .open:
            return item.status != .done
        case .overdue:
            return item.isOverdue
        case .done:
            return item.status == .done
        }
    }

    private func matchesSearch(_ entry: ActionItemEntry, query: String) -> Bool {
        guard !query.isEmpty else { return true }
        return entry.item.description.localizedCaseInsensitiveContains(query)
            || entry.item.owner.localizedCaseInsensitiveContains(query)
            || entry.meeting.title.localizedCaseInsensitiveContains(query)
    }

    private func compareEntries(_ lhs: ActionItemEntry, _ rhs: ActionItemEntry) -> Bool {
        if lhs.item.isOverdue != rhs.item.isOverdue {
            return lhs.item.isOverdue
        }
        switch (lhs.item.dueDate, rhs.item.dueDate) {
        case (.some(let lhsDate), .some(let rhsDate)) where lhsDate != rhsDate:
            return lhsDate < rhsDate
        case (.some, .none):
            return true
        case (.none, .some):
            return false
        default:
            return lhs.meeting.date > rhs.meeting.date
        }
    }
}
