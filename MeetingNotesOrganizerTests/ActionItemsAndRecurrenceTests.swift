import PDFKit
import XCTest
@testable import MeetingNotesOrganizer

// MARK: - Action Items And Recurrence Tests

/// Unit test suite verifying cross-meeting ActionItemsViewModel, MeetingDetailViewModel recurrence, and Markdown export.
@MainActor
final class ActionItemsAndRecurrenceTests: XCTestCase {
    // MARK: - Properties

    private var temporaryDirectoryURL: URL = URL(fileURLWithPath: NSTemporaryDirectory())

    // MARK: - Setup & Teardown

    override func setUp() async throws {
        temporaryDirectoryURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("action_items_tests_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: temporaryDirectoryURL, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: temporaryDirectoryURL)
    }

    // MARK: - ActionItemsViewModel Tests

    /// Verifies filtering (All, Open, Overdue, Done), search, and status updates across meetings.
    func testActionItemsFilteringSearchAndStatusUpdate() throws {
        let storeURL = temporaryDirectoryURL.appendingPathComponent("actions.sqlite")
        let store = MeetingStore(storeURL: storeURL)

        let pastDate = Calendar.current.date(byAdding: .day, value: -3, to: Date())
        let futureDate = Calendar.current.date(byAdding: .day, value: 3, to: Date())

        let overdueItem = ActionItem(description: "Fix crash", owner: "Maya", status: .open, dueDate: pastDate)
        let upcomingItem = ActionItem(description: "Write tests", owner: "Liam", status: .inProgress, dueDate: futureDate)
        let doneItem = ActionItem(description: "Deploy beta", owner: "Maya", status: .done, dueDate: pastDate)

        store.add(Meeting(
            id: UUID(),
            title: "Release Sync",
            date: Date(),
            project: .department,
            attendees: ["Maya", "Liam"],
            discussionPoints: [],
            decisions: [],
            actionItems: [overdueItem, upcomingItem, doneItem]
        ))

        let viewModel = ActionItemsViewModel(store: store)
        XCTAssertEqual(viewModel.filteredEntries.count, 3)

        viewModel.selectedFilter = .overdue
        XCTAssertEqual(viewModel.filteredEntries.map(\.item.id), [overdueItem.id])

        viewModel.selectedFilter = .open
        XCTAssertEqual(viewModel.filteredEntries.count, 2)

        viewModel.selectedFilter = .done
        XCTAssertEqual(viewModel.filteredEntries.map(\.item.id), [doneItem.id])

        viewModel.selectedFilter = .all
        viewModel.searchText = "Liam"
        XCTAssertEqual(viewModel.filteredEntries.map(\.item.id), [upcomingItem.id])

        // Mark overdue item done via ActionItemsViewModel
        viewModel.searchText = ""
        viewModel.selectedFilter = .overdue
        let overdueEntry = try XCTUnwrap(viewModel.filteredEntries.first)
        viewModel.updateStatus(of: overdueEntry, to: .done)
        XCTAssertTrue(viewModel.filteredEntries.isEmpty)
    }

    // MARK: - Recurrence & Markdown Export Tests

    /// Verifies scheduling the next occurrence advances the date by the meeting's recurrence interval.
    func testScheduleNextOccurrenceCreatesWeeklyFollowUp() throws {
        let storeURL = temporaryDirectoryURL.appendingPathComponent("recurrence.sqlite")
        let store = MeetingStore(storeURL: storeURL)

        let baseDate = Date(timeIntervalSince1970: 1_750_000_000)
        let meeting = Meeting(
            id: UUID(),
            title: "Weekly Standup",
            date: baseDate,
            project: .wiproCoE,
            recurrence: .weekly,
            attendees: ["Asha", "Vikram"],
            discussionPoints: ["Progress check"],
            decisions: ["Continue sprint"],
            actionItems: []
        )
        store.add(meeting)

        let detailViewModel = MeetingDetailViewModel(meetingID: meeting.id, store: store)
        let scheduled = try XCTUnwrap(detailViewModel.scheduleNextOccurrence())

        XCTAssertEqual(store.meetings.count, 2)
        XCTAssertEqual(scheduled.title, "Weekly Standup")
        XCTAssertEqual(scheduled.recurrence, .weekly)
        XCTAssertEqual(scheduled.date, RecurrenceInterval.weekly.nextDate(after: baseDate))
        XCTAssertNotNil(detailViewModel.scheduledOccurrenceMessage)
    }

    /// Verifies MeetingMarkdownFormatter includes title, project, recurrence, and action items.
    func testMarkdownFormatterExportsExpectedSections() {
        let meeting = Meeting(
            id: UUID(),
            title: "Architecture Sync",
            date: Date(),
            project: .research,
            recurrence: .monthly,
            attendees: ["Asha", "Rahul"],
            discussionPoints: ["SwiftData schema"],
            decisions: ["Adopt cascade delete"],
            actionItems: [
                ActionItem(description: "Publish notes", owner: "Asha", status: .done),
                ActionItem(description: "Review PR", owner: "Rahul", status: .open)
            ]
        )

        let markdown = MeetingMarkdownFormatter.markdown(for: meeting)

        XCTAssertTrue(markdown.contains("# Architecture Sync"))
        XCTAssertTrue(markdown.contains("- **Project:** Research"))
        XCTAssertTrue(markdown.contains("- **Recurrence:** Monthly"))
        XCTAssertTrue(markdown.contains("- [x] Publish notes — **Asha** (Done)"))
        XCTAssertTrue(markdown.contains("- [ ] Review PR — **Rahul** (Open)"))
    }

    /// Verifies MeetingPDFExporter renders a valid multi-page PDF containing meeting content and writes to disk in background.
    func testPDFExporterCreatesValidMultiPagePDF() async throws {
        let discussion = (1...65).map { "Discussion item #\($0): Detailed architecture alignment and rollout plan." }
        let meeting = Meeting(
            id: UUID(),
            title: "Q4 Architecture & Planning!",
            date: Date(),
            project: .wiproCoE,
            recurrence: .monthly,
            attendees: ["Asha Rao", "Vikram Shah"],
            discussionPoints: discussion,
            decisions: ["Adopt SwiftData and PDF export"],
            actionItems: [
                ActionItem(
                    description: "Verify PDF pagination",
                    owner: "Asha Rao",
                    status: .open,
                    dueDate: Calendar.current.date(byAdding: .day, value: -2, to: Date())
                )
            ]
        )

        let exportedURL = try await MeetingPDFExporter.exportPDFInBackground(
            for: meeting,
            directory: temporaryDirectoryURL
        )

        XCTAssertEqual(exportedURL.lastPathComponent, "Q4_Architecture_Planning.pdf")
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportedURL.path))

        let document = try XCTUnwrap(PDFDocument(url: exportedURL))
        XCTAssertGreaterThan(document.pageCount, 1, "Long meetings should paginate cleanly across multiple PDF pages.")

        let fullText = document.string ?? ""
        XCTAssertTrue(fullText.contains("Q4 Architecture & Planning!"))
        XCTAssertTrue(fullText.contains("Wipro CoE"))
        XCTAssertTrue(fullText.contains("Verify PDF pagination"))
        XCTAssertTrue(fullText.contains("OVERDUE"))
    }
}
