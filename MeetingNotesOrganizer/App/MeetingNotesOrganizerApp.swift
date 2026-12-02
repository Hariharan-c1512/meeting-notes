import SwiftData
import SwiftUI

// MARK: - App Entry Point

/// App entry point. Creates app-wide dependencies once and injects them into the view hierarchy.
@main
struct MeetingNotesOrganizerApp: App {
    // MARK: - App State

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var meetingStore = MeetingStore()
    @StateObject private var authViewModel = AuthViewModel()

    // MARK: - Scene

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(meetingStore)
                .environmentObject(authViewModel)
                .modelContainer(meetingStore.modelContainer)
                .onChange(of: scenePhase) { _, newPhase in
                    switch newPhase {
                    case .inactive, .background:
                        meetingStore.flushPendingChanges()
                    case .active:
                        meetingStore.refreshFromStore()
                    @unknown default:
                        break
                    }
                }
        }
    }
}
