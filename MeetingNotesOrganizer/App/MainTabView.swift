import SwiftUI

// MARK: - App Tab

/// Top-level tabs available after authentication.
enum AppTab: Hashable {
    case dashboard
    case meetings
    case actionItems
}

// MARK: - Main Tab View

/// Primary tabbed navigation: Dashboard, Meetings list, and Action Items tracker.
struct MainTabView: View {
    // MARK: - Environment & State

    @EnvironmentObject private var store: MeetingStore
    @State private var selectedTab: AppTab = .dashboard
    @State private var actionItemsFilter: ActionItemFilter = .all

    // MARK: - Body

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                DashboardView(
                    store: store,
                    onSelectMeetings: {
                        selectedTab = .meetings
                    },
                    onSelectActionItems: { filter in
                        actionItemsFilter = filter
                        selectedTab = .actionItems
                    }
                )
            }
            .tabItem {
                Label("Dashboard", systemImage: "square.grid.2x2")
            }
            .tag(AppTab.dashboard)

            NavigationStack {
                MeetingListView(store: store)
            }
            .tabItem {
                Label("Meetings", systemImage: "list.bullet")
            }
            .tag(AppTab.meetings)

            NavigationStack {
                ActionItemsView(store: store, externalFilter: $actionItemsFilter)
            }
            .tabItem {
                Label("Action Items", systemImage: "checklist")
            }
            .tag(AppTab.actionItems)
        }
    }
}
