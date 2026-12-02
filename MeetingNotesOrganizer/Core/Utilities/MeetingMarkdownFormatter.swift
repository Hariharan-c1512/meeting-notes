import Foundation

// MARK: - Meeting Markdown Formatter

/// Formats a Meeting record into clean Markdown text for sharing and exporting.
enum MeetingMarkdownFormatter {
    // MARK: - Formatting

    /// Produces a structured Markdown document summarizing the meeting details and action items.
    /// - Parameter meeting: The meeting to export.
    /// - Returns: Formatted Markdown string.
    static func markdown(for meeting: Meeting) -> String {
        var lines: [String] = []
        lines.append("# \(meeting.title)")
        lines.append("")
        lines.append("- **Date:** \(meeting.date.formatted(date: .complete, time: .shortened))")
        lines.append("- **Project:** \(meeting.project.rawValue)")
        if meeting.recurrence != .none {
            lines.append("- **Recurrence:** \(meeting.recurrence.rawValue)")
        }

        appendBulletSection(title: "Attendees", items: meeting.attendees, emptyFallback: "_None recorded._", to: &lines)
        appendBulletSection(title: "Discussion Points", items: meeting.discussionPoints, emptyFallback: "_None recorded._", to: &lines)
        appendBulletSection(title: "Decisions", items: meeting.decisions, emptyFallback: "_None recorded._", to: &lines)

        lines.append("")
        lines.append("## Action Items")
        if meeting.actionItems.isEmpty {
            lines.append("- _No action items._")
        } else {
            for item in meeting.actionItems {
                let checkbox = item.status == .done ? "[x]" : "[ ]"
                var details = "\(item.description) — **\(item.owner)** (\(item.status.rawValue))"
                if let dueDate = item.dueDate {
                    let formattedDate = dueDate.formatted(date: .abbreviated, time: .omitted)
                    let overdueTag = item.isOverdue ? " - OVERDUE" : ""
                    details += " | Due: \(formattedDate)\(overdueTag)"
                }
                lines.append("- \(checkbox) \(details)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Helpers

    private static func appendBulletSection(
        title: String,
        items: [String],
        emptyFallback: String,
        to lines: inout [String]
    ) {
        lines.append("")
        lines.append("## \(title)")
        if items.isEmpty {
            lines.append("- \(emptyFallback)")
        } else {
            for item in items {
                lines.append("- \(item)")
            }
        }
    }
}
