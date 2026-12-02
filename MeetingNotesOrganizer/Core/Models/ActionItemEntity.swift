import Foundation
import SwiftData

// MARK: - SwiftData Action Item Entity

/// SwiftData persistence model representing an action item belonging to a meeting.
@Model
final class ActionItemEntity {
    // MARK: - Persisted Properties

    @Attribute(.unique) var id: UUID
    var descriptionText: String
    var owner: String
    var statusRawValue: String
    var dueDate: Date?
    var sortOrder: Int
    var meeting: MeetingEntity?

    // MARK: - Initialization

    /// Creates a SwiftData ActionItemEntity from field values.
    init(
        id: UUID = UUID(),
        descriptionText: String,
        owner: String,
        statusRawValue: String = ActionStatus.open.rawValue,
        dueDate: Date? = nil,
        sortOrder: Int = 0,
        meeting: MeetingEntity? = nil
    ) {
        self.id = id
        self.descriptionText = descriptionText
        self.owner = owner
        self.statusRawValue = statusRawValue
        self.dueDate = dueDate
        self.sortOrder = sortOrder
        self.meeting = meeting
    }

    /// Creates a SwiftData ActionItemEntity from a domain ActionItem value.
    convenience init(from item: ActionItem, sortOrder: Int, meeting: MeetingEntity? = nil) {
        self.init(
            id: item.id,
            descriptionText: item.description,
            owner: item.owner,
            statusRawValue: item.status.rawValue,
            dueDate: item.dueDate,
            sortOrder: sortOrder,
            meeting: meeting
        )
    }

    // MARK: - Mapping

    /// Updates persisted fields in place from a domain ActionItem value.
    func update(from item: ActionItem, sortOrder: Int) {
        descriptionText = item.description
        owner = item.owner
        statusRawValue = item.status.rawValue
        dueDate = item.dueDate
        self.sortOrder = sortOrder
    }

    /// Converts this SwiftData entity into a domain ActionItem value.
    func toDomain() -> ActionItem {
        ActionItem(
            id: id,
            description: descriptionText,
            owner: owner,
            status: ActionStatus(rawValue: statusRawValue) ?? .open,
            dueDate: dueDate
        )
    }
}
