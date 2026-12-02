import Foundation
import SwiftData

// MARK: - SwiftData Meeting Entity

/// SwiftData persistence model representing a recorded meeting and its action items.
@Model
final class MeetingEntity {
    // MARK: - Persisted Properties

    @Attribute(.unique) var id: UUID
    var title: String
    var date: Date
    var projectRawValue: String
    var recurrenceRawValue: String = RecurrenceInterval.none.rawValue
    var attendees: [String]
    var discussionPoints: [String]
    var decisions: [String]

    @Relationship(deleteRule: .cascade, inverse: \ActionItemEntity.meeting)
    var actionItems: [ActionItemEntity]

    // MARK: - Initialization

    /// Creates a SwiftData MeetingEntity from field values.
    init(
        id: UUID = UUID(),
        title: String,
        date: Date,
        projectRawValue: String,
        recurrenceRawValue: String = RecurrenceInterval.none.rawValue,
        attendees: [String],
        discussionPoints: [String],
        decisions: [String],
        actionItems: [ActionItemEntity] = []
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.projectRawValue = projectRawValue
        self.recurrenceRawValue = recurrenceRawValue
        self.attendees = attendees
        self.discussionPoints = discussionPoints
        self.decisions = decisions
        self.actionItems = actionItems
    }

    /// Creates a SwiftData MeetingEntity from a domain Meeting value.
    convenience init(from meeting: Meeting) {
        self.init(
            id: meeting.id,
            title: meeting.title,
            date: meeting.date,
            projectRawValue: meeting.project.rawValue,
            recurrenceRawValue: meeting.recurrence.rawValue,
            attendees: meeting.attendees,
            discussionPoints: meeting.discussionPoints,
            decisions: meeting.decisions
        )
        self.actionItems = meeting.actionItems.enumerated().map { index, item in
            ActionItemEntity(from: item, sortOrder: index, meeting: self)
        }
    }

    // MARK: - Mapping

    /// Converts this SwiftData entity into a domain Meeting value, preserving action item order.
    func toDomain() -> Meeting {
        let orderedItems = actionItems
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { $0.toDomain() }

        return Meeting(
            id: id,
            title: title,
            date: date,
            project: Project(rawValue: projectRawValue) ?? .other,
            recurrence: RecurrenceInterval(rawValue: recurrenceRawValue) ?? .none,
            attendees: attendees,
            discussionPoints: discussionPoints,
            decisions: decisions,
            actionItems: orderedItems
        )
    }
}
