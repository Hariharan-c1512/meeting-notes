import Foundation

// MARK: - Meeting Model

/// A recorded meeting record. Contains metadata, attendees, discussion points, decisions, and action items.
struct Meeting: Identifiable, Codable, Equatable, Sendable {
    // MARK: - Properties

    let id: UUID
    var title: String
    var date: Date
    var project: Project
    var recurrence: RecurrenceInterval
    var attendees: [String]
    var discussionPoints: [String]
    var decisions: [String]
    var actionItems: [ActionItem]

    // MARK: - Initialization

    /// Creates a Meeting value with optional recurrence defaulting to `.none`.
    init(
        id: UUID,
        title: String,
        date: Date,
        project: Project,
        recurrence: RecurrenceInterval = .none,
        attendees: [String],
        discussionPoints: [String],
        decisions: [String],
        actionItems: [ActionItem]
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.project = project
        self.recurrence = recurrence
        self.attendees = attendees
        self.discussionPoints = discussionPoints
        self.decisions = decisions
        self.actionItems = actionItems
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case date
        case project
        case recurrence
        case attendees
        case discussionPoints
        case decisions
        case actionItems
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        date = try container.decode(Date.self, forKey: .date)
        project = try container.decode(Project.self, forKey: .project)
        recurrence = try container.decodeIfPresent(RecurrenceInterval.self, forKey: .recurrence) ?? .none
        attendees = try container.decode([String].self, forKey: .attendees)
        discussionPoints = try container.decode([String].self, forKey: .discussionPoints)
        decisions = try container.decode([String].self, forKey: .decisions)
        actionItems = try container.decode([ActionItem].self, forKey: .actionItems)
    }

    // MARK: - Computed Properties

    /// Action items that are not yet Done (Open or In Progress).
    var openActionItemCount: Int {
        actionItems.filter { $0.status != .done }.count
    }

    /// Action items marked as Done.
    var completedActionItemCount: Int {
        actionItems.filter { $0.status == .done }.count
    }

    /// Action items that are not Done and past their due date.
    var overdueActionItemCount: Int {
        actionItems.filter { $0.isOverdue }.count
    }
}
