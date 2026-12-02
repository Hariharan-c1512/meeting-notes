import Combine
import Foundation
import SwiftData

// MARK: - Meeting Store

/// Single source of truth for meeting persistence and state backed by SwiftData.
/// Keeps domain Meeting snapshots published to SwiftUI views and persists changes via ModelContext.
@MainActor
final class MeetingStore: ObservableObject {
    // MARK: - Published Properties

    @Published private(set) var meetings: [Meeting] = []
    @Published private(set) var dataRecoveryNotice: String?

    // MARK: - SwiftData & Dependencies

    let modelContainer: ModelContainer
    private let modelContext: ModelContext
    private let legacyFileURL: URL?
    private let notificationService: NotificationScheduling

    // MARK: - Initialization

    /// Initializes the store with SwiftData persistence, optional legacy JSON import, and due-date reminders.
    /// - Parameters:
    ///   - fileURL: Optional legacy JSON file URL. When provided without `storeURL`, uses an isolated in-memory SwiftData container (ideal for unit tests).
    ///   - storeURL: Optional SQLite store URL for persistent SwiftData testing. Defaults to SwiftData's managed on-disk store in production.
    ///   - notificationService: Service handling local due-date notifications for action items.
    init(
        fileURL: URL? = nil,
        storeURL: URL? = nil,
        notificationService: NotificationScheduling = NotificationService()
    ) {
        self.legacyFileURL = fileURL
        self.notificationService = notificationService
        let schema = Schema([MeetingEntity.self, ActionItemEntity.self])

        let configuration: ModelConfiguration
        if let storeURL {
            configuration = ModelConfiguration(schema: schema, url: storeURL)
        } else if fileURL != nil {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        }

        let container: ModelContainer
        var initialNotice: String?
        do {
            container = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            print("Failed to open SwiftData store: \(error). Falling back to in-memory store.")
            do {
                let fallbackConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                container = try ModelContainer(for: schema, configurations: [fallbackConfig])
                initialNotice = "Local database could not be opened. Running with a temporary in-memory store."
            } catch {
                fatalError("Unable to create SwiftData ModelContainer: \(error)")
            }
        }

        self.modelContainer = container
        self.modelContext = ModelContext(container)
        self.dataRecoveryNotice = initialNotice

        load()
    }

    /// Resolves the legacy JSON storage URL in the user's Documents directory.
    static var defaultFileURL: URL {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return documentsDirectory.appendingPathComponent("meetings.json")
    }

    // MARK: - Notice Dismissal

    /// Dismisses the data recovery notice once acknowledged by the user.
    func dismissRecoveryNotice() {
        dataRecoveryNotice = nil
    }

    // MARK: - Lifecycle & Background Persistence

    /// Flushes any pending SwiftData changes to SQLite when the app enters the background or becomes inactive.
    func flushPendingChanges() {
        if modelContext.hasChanges {
            saveContextAndRefresh()
        }
    }

    /// Reloads meeting snapshots from SwiftData when the app becomes active so date-sensitive statuses stay current.
    func refreshFromStore() {
        meetings = fetchAllEntities().map { $0.toDomain() }
    }

    // MARK: - Meeting Mutations

    /// Adds a new meeting to SwiftData and schedules due-date reminders.
    /// - Parameter meeting: The meeting to insert.
    func add(_ meeting: Meeting) {
        if fetchEntity(withID: meeting.id) != nil {
            update(meeting)
            return
        }

        let entity = MeetingEntity(from: meeting)
        modelContext.insert(entity)
        saveContextAndRefresh()
        notificationService.syncReminders(for: meeting)
    }

    /// Updates an existing meeting and its action items in SwiftData, keeping due-date reminders synced.
    /// - Parameter meeting: The meeting containing updated values.
    func update(_ meeting: Meeting) {
        guard let entity = fetchEntity(withID: meeting.id) else { return }

        let updatedIDs = Set(meeting.actionItems.map(\.id))
        let removedItemIDs = entity.actionItems.map(\.id).filter { !updatedIDs.contains($0) }

        entity.title = meeting.title
        entity.date = meeting.date
        entity.projectRawValue = meeting.project.rawValue
        entity.recurrenceRawValue = meeting.recurrence.rawValue
        entity.attendees = meeting.attendees
        entity.discussionPoints = meeting.discussionPoints
        entity.decisions = meeting.decisions

        syncActionItems(on: entity, with: meeting.actionItems)
        saveContextAndRefresh()

        notificationService.cancelReminders(for: removedItemIDs)
        notificationService.syncReminders(for: meeting)
    }

    /// Permanently removes a meeting and its action items from SwiftData and cancels pending reminders.
    /// - Parameter meeting: The meeting to delete.
    func delete(_ meeting: Meeting) {
        guard let entity = fetchEntity(withID: meeting.id) else { return }
        notificationService.cancelReminders(for: meeting)
        modelContext.delete(entity)
        saveContextAndRefresh()
    }

    // MARK: - Loading & Migration

    /// Loads meetings from SwiftData, migrating legacy JSON when present or starting empty.
    private func load() {
        let existingEntities = fetchAllEntities()
        if !existingEntities.isEmpty {
            meetings = existingEntities.map { $0.toDomain() }
            return
        }

        let jsonURL = legacyFileURL ?? MeetingStore.defaultFileURL
        if FileManager.default.fileExists(atPath: jsonURL.path) {
            migrateLegacyJSON(from: jsonURL, archiveOriginal: legacyFileURL == nil)
            return
        }

        meetings = []
    }

    /// Imports meetings from a legacy JSON file into SwiftData, backing up corrupted files if decoding fails.
    private func migrateLegacyJSON(from jsonURL: URL, archiveOriginal: Bool) {
        do {
            let data = try Data(contentsOf: jsonURL)
            let decoded = try JSONDecoder().decode([Meeting].self, from: data)
            for meeting in decoded {
                modelContext.insert(MeetingEntity(from: meeting))
                notificationService.syncReminders(for: meeting)
            }
            if archiveOriginal {
                archiveLegacyFile(at: jsonURL, prefix: "meetings_migrated")
            }
            saveContextAndRefresh()
        } catch {
            print("Failed to decode legacy meetings: \(error). Creating backup.")
            backupCorruptedFile(at: jsonURL, removeOriginal: archiveOriginal)
            meetings = []
        }
    }

    // MARK: - SwiftData Helpers

    private func fetchAllEntities() -> [MeetingEntity] {
        let descriptor = FetchDescriptor<MeetingEntity>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        do {
            return try modelContext.fetch(descriptor)
        } catch {
            print("Failed to fetch meetings from SwiftData: \(error)")
            return []
        }
    }

    private func fetchEntity(withID targetID: UUID) -> MeetingEntity? {
        let predicate = #Predicate<MeetingEntity> { $0.id == targetID }
        var descriptor = FetchDescriptor<MeetingEntity>(predicate: predicate)
        descriptor.fetchLimit = 1
        return try? modelContext.fetch(descriptor).first
    }

    private func syncActionItems(on entity: MeetingEntity, with updatedItems: [ActionItem]) {
        let updatedIDs = Set(updatedItems.map(\.id))
        var existingByID: [UUID: ActionItemEntity] = [:]

        for existingItem in entity.actionItems {
            if updatedIDs.contains(existingItem.id) {
                existingByID[existingItem.id] = existingItem
            } else {
                modelContext.delete(existingItem)
            }
        }

        var syncedEntities: [ActionItemEntity] = []
        for (index, item) in updatedItems.enumerated() {
            if let existingItem = existingByID[item.id] {
                existingItem.update(from: item, sortOrder: index)
                syncedEntities.append(existingItem)
            } else {
                let newItem = ActionItemEntity(from: item, sortOrder: index, meeting: entity)
                modelContext.insert(newItem)
                syncedEntities.append(newItem)
            }
        }
        entity.actionItems = syncedEntities
    }

    private func saveContextAndRefresh() {
        do {
            try modelContext.save()
        } catch {
            print("Failed to save SwiftData context: \(error)")
        }
        meetings = fetchAllEntities().map { $0.toDomain() }
    }

    // MARK: - Legacy File Recovery Helpers

    private func archiveLegacyFile(at fileURL: URL, prefix: String) {
        let timestamp = Int(Date().timeIntervalSince1970)
        let archiveURL = fileURL.deletingLastPathComponent().appendingPathComponent("\(prefix)_\(timestamp).json")
        do {
            if FileManager.default.fileExists(atPath: archiveURL.path) {
                try FileManager.default.removeItem(at: archiveURL)
            }
            try FileManager.default.moveItem(at: fileURL, to: archiveURL)
        } catch {
            print("Failed to archive legacy meetings file: \(error)")
        }
    }

    private func backupCorruptedFile(at fileURL: URL, removeOriginal: Bool) {
        let timestamp = Int(Date().timeIntervalSince1970)
        let backupFileName = "meetings_backup_\(timestamp).json"
        let backupURL = fileURL.deletingLastPathComponent().appendingPathComponent(backupFileName)

        do {
            if FileManager.default.fileExists(atPath: backupURL.path) {
                try FileManager.default.removeItem(at: backupURL)
            }
            try FileManager.default.copyItem(at: fileURL, to: backupURL)
            if removeOriginal {
                try? FileManager.default.removeItem(at: fileURL)
            }
            dataRecoveryNotice = "Corrupted meeting data was detected. A backup was saved to '\(backupFileName)' and an empty list was started."
        } catch {
            print("Failed to create safety backup: \(error)")
            dataRecoveryNotice = "Corrupted meeting data was detected. Starting with an empty list."
        }
    }
}
