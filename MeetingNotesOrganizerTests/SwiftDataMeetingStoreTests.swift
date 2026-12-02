import SwiftData
import XCTest
@testable import MeetingNotesOrganizer

// MARK: - SwiftData Meeting Store Tests

/// Unit test suite verifying SwiftData persistence, updates, cascade deletion, reminders, and legacy JSON migration.
@MainActor
final class SwiftDataMeetingStoreTests: XCTestCase {
    // MARK: - Properties

    private var temporaryDirectoryURL: URL = URL(fileURLWithPath: NSTemporaryDirectory())

    // MARK: - Setup & Teardown

    override func setUp() async throws {
        temporaryDirectoryURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("swiftdata_tests_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: temporaryDirectoryURL, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: temporaryDirectoryURL)
    }

    // MARK: - Test Cases

    /// Verifies fresh SwiftData stores start empty and persist added meetings, recurrence, and ordered items across reloads.
    func testSwiftDataPersistsMeetingsAcrossStoreReloads() throws {
        let storeURL = temporaryDirectoryURL.appendingPathComponent("meetings.sqlite")
        let notificationSpy = NotificationSpy()
        let firstStore = MeetingStore(storeURL: storeURL, notificationService: notificationSpy)
        XCTAssertTrue(firstStore.meetings.isEmpty, "Fresh SwiftData store should start empty without mock data.")

        let firstItem = ActionItem(description: "First action", owner: "Asha", status: .open, dueDate: nil)
        let secondItem = ActionItem(description: "Second action", owner: "Vikram", status: .inProgress, dueDate: Date())
        let createdMeeting = Meeting(
            id: UUID(),
            title: "SwiftData Migration Review",
            date: Date().addingTimeInterval(60),
            project: .research,
            recurrence: .weekly,
            attendees: ["Asha", "Vikram"],
            discussionPoints: ["Evaluate SwiftData schema"],
            decisions: ["Adopt ModelContainer"],
            actionItems: [firstItem, secondItem]
        )

        firstStore.add(createdMeeting)
        XCTAssertEqual(firstStore.meetings.count, 1)
        XCTAssertEqual(notificationSpy.syncedMeetingIDs, [createdMeeting.id])

        // Reload a fresh MeetingStore instance backed by the same SQLite store
        let reloadedStore = MeetingStore(storeURL: storeURL, notificationService: notificationSpy)
        XCTAssertEqual(reloadedStore.meetings.count, 1)

        let loadedMeeting = try XCTUnwrap(reloadedStore.meetings.first { $0.id == createdMeeting.id })
        XCTAssertEqual(loadedMeeting.title, "SwiftData Migration Review")
        XCTAssertEqual(loadedMeeting.project, .research)
        XCTAssertEqual(loadedMeeting.recurrence, .weekly)
        XCTAssertEqual(loadedMeeting.actionItems.map(\.id), [firstItem.id, secondItem.id])
        XCTAssertEqual(loadedMeeting.actionItems.last?.status, .inProgress)
    }

    /// Verifies that updating action items syncs children and deleting a meeting cascades cleanly and cancels reminders.
    func testSwiftDataUpdatesAndDeletesWithCascade() throws {
        let storeURL = temporaryDirectoryURL.appendingPathComponent("cascade.sqlite")
        let notificationSpy = NotificationSpy()
        let store = MeetingStore(storeURL: storeURL, notificationService: notificationSpy)
        XCTAssertTrue(store.meetings.isEmpty)

        let itemA = ActionItem(description: "Task A", owner: "Neha", status: .open)
        let itemB = ActionItem(description: "Task B", owner: "Rahul", status: .open)
        let meeting = Meeting(
            id: UUID(),
            title: "Initial Title",
            date: Date(),
            project: .department,
            recurrence: .monthly,
            attendees: ["Neha", "Rahul"],
            discussionPoints: ["Point 1"],
            decisions: ["Decision 1"],
            actionItems: [itemA, itemB]
        )

        store.add(meeting)

        // Update title, mark itemA done, drop itemB, add itemC
        let itemAUpdated = ActionItem(id: itemA.id, description: "Task A", owner: "Neha", status: .done)
        let itemC = ActionItem(description: "Task C", owner: "Priya", status: .inProgress)
        var updatedMeeting = meeting
        updatedMeeting.title = "Updated Title"
        updatedMeeting.actionItems = [itemAUpdated, itemC]
        store.update(updatedMeeting)

        XCTAssertTrue(notificationSpy.canceledActionItemIDs.contains(itemB.id))

        let context = ModelContext(store.modelContainer)
        let actionItemsAfterUpdate = try context.fetch(FetchDescriptor<ActionItemEntity>())
        XCTAssertEqual(actionItemsAfterUpdate.count, 2)

        let reloaded = MeetingStore(storeURL: storeURL, notificationService: notificationSpy)
        let loaded = try XCTUnwrap(reloaded.meetings.first { $0.id == meeting.id })
        XCTAssertEqual(loaded.title, "Updated Title")
        XCTAssertEqual(loaded.recurrence, .monthly)
        XCTAssertEqual(loaded.actionItems.map(\.description), ["Task A", "Task C"])
        XCTAssertEqual(loaded.actionItems.first?.status, .done)

        // Delete meeting and verify cascade deletion removes child ActionItemEntity rows
        reloaded.flushPendingChanges()
        reloaded.refreshFromStore()
        XCTAssertEqual(reloaded.meetings.count, 1)

        reloaded.delete(loaded)
        XCTAssertTrue(reloaded.meetings.isEmpty)
        XCTAssertTrue(notificationSpy.canceledMeetingIDs.contains(loaded.id))

        let verifyContext = ModelContext(reloaded.modelContainer)
        XCTAssertEqual(try verifyContext.fetchCount(FetchDescriptor<MeetingEntity>()), 0)
        XCTAssertEqual(try verifyContext.fetchCount(FetchDescriptor<ActionItemEntity>()), 0)
    }

    /// Verifies legacy JSON import and corrupted JSON safety backup recovery.
    func testLegacyJSONMigrationAndCorruptedBackup() throws {
        let legacyURL = temporaryDirectoryURL.appendingPathComponent("legacy_meetings.json")
        let legacyMeeting = Meeting(
            id: UUID(),
            title: "Legacy Imported Meeting",
            date: Date(),
            project: .events,
            attendees: ["Priya"],
            discussionPoints: ["Legacy topic"],
            decisions: ["Keep history"],
            actionItems: []
        )
        try JSONEncoder().encode([legacyMeeting]).write(to: legacyURL)

        let migratedStore = MeetingStore(fileURL: legacyURL)
        XCTAssertEqual(migratedStore.meetings.count, 1)
        XCTAssertEqual(migratedStore.meetings.first?.title, "Legacy Imported Meeting")
        XCTAssertEqual(migratedStore.meetings.first?.recurrence, RecurrenceInterval.none)
        XCTAssertNil(migratedStore.dataRecoveryNotice)

        let corruptURL = temporaryDirectoryURL.appendingPathComponent("corrupt_meetings.json")
        try Data("{not valid json".utf8).write(to: corruptURL)

        let recoveredStore = MeetingStore(fileURL: corruptURL)
        XCTAssertTrue(recoveredStore.meetings.isEmpty)
        XCTAssertNotNil(recoveredStore.dataRecoveryNotice)

        let directoryContents = try FileManager.default.contentsOfDirectory(atPath: temporaryDirectoryURL.path)
        XCTAssertTrue(directoryContents.contains { $0.hasPrefix("meetings_backup_") })
    }
}

// MARK: - Test Doubles

private final class NotificationSpy: NotificationScheduling {
    private(set) var syncedMeetingIDs: [UUID] = []
    private(set) var canceledMeetingIDs: [UUID] = []
    private(set) var canceledActionItemIDs: [UUID] = []

    func syncReminders(for meeting: Meeting) {
        syncedMeetingIDs.append(meeting.id)
    }

    func cancelReminders(for meeting: Meeting) {
        canceledMeetingIDs.append(meeting.id)
    }

    func cancelReminders(for actionItemIDs: [UUID]) {
        canceledActionItemIDs.append(contentsOf: actionItemIDs)
    }
}
