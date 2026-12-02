import SwiftUI

// MARK: - Dashboard View

/// Home screen: summary metric cards, data safety notices, the most recent meeting, and quick actions.
struct DashboardView: View {
    // MARK: - Environment & State

    @EnvironmentObject private var authViewModel: AuthViewModel
    @StateObject private var viewModel: DashboardViewModel
    @State private var showingAddMeeting = false
    @State private var showingProfile = false
    private let store: MeetingStore
    private let onSelectMeetings: () -> Void
    private let onSelectActionItems: (ActionItemFilter) -> Void

    // MARK: - Initialization

    /// Initializes DashboardView with the shared MeetingStore and tab navigation callbacks.
    /// - Parameters:
    ///   - store: Data store providing meeting records.
    ///   - onSelectMeetings: Called when the Meetings summary card is tapped.
    ///   - onSelectActionItems: Called with the target filter when an action item card is tapped.
    init(
        store: MeetingStore,
        onSelectMeetings: @escaping () -> Void = {},
        onSelectActionItems: @escaping (ActionItemFilter) -> Void = { _ in }
    ) {
        self.store = store
        self.onSelectMeetings = onSelectMeetings
        self.onSelectActionItems = onSelectActionItems
        _viewModel = StateObject(wrappedValue: DashboardViewModel(store: store))
    }

    // MARK: - Body

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                profileHeaderCard

                if let notice = viewModel.dataRecoveryNotice {
                    recoveryNoticeCard(notice)
                }

                statsGrid

                Text("Most Recent Meeting")
                    .font(.headline)

                if let recent = viewModel.mostRecentMeeting {
                    NavigationLink(value: recent.id) {
                        MeetingRowView(meeting: recent)
                    }
                    .buttonStyle(.plain)
                } else {
                    EmptyStateView(
                        systemImage: "tray",
                        title: "No meetings yet",
                        message: "Tap + to record your first meeting."
                    )
                }
            }
            .padding()
        }
        .navigationTitle("Dashboard")
        .inlineNavigationBarTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Log Out") {
                    authViewModel.logOut()
                }
            }

            ToolbarItem(placement: .trailingBarItem) {
                Button {
                    showingAddMeeting = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showingAddMeeting) {
            AddMeetingView(store: store)
        }
        .sheet(isPresented: $showingProfile) {
            ProfileView()
        }
        .navigationDestination(for: UUID.self) { meetingID in
            MeetingDetailView(meetingID: meetingID, store: store)
        }
    }

    // MARK: - Subviews

    private var profileHeaderCard: some View {
        Button {
            showingProfile = true
        } label: {
            CardView {
                HStack(spacing: 12) {
                    ProfileAvatarView(imageData: authViewModel.profileImageData, size: 48)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(authViewModel.signedInDisplayLabel)
                            .font(.subheadline.bold())
                            .foregroundStyle(.primary)

                        Text(profileCardSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var profileCardSubtitle: String {
        if let affiliation = authViewModel.userProfile.affiliationSummary {
            return affiliation
        }
        if let email = authViewModel.effectiveEmail,
           email != authViewModel.signedInDisplayLabel {
            return email
        }
        return "Tap to manage profile & details"
    }

    private var statsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            Button {
                onSelectMeetings()
            } label: {
                StatCard(title: "Meetings", value: "\(viewModel.totalMeetings)", systemImage: "calendar")
            }
            .buttonStyle(.plain)

            Button {
                onSelectActionItems(.open)
            } label: {
                StatCard(title: "Open Actions", value: "\(viewModel.openActionItems)", systemImage: "exclamationmark.circle")
            }
            .buttonStyle(.plain)

            Button {
                onSelectActionItems(.done)
            } label: {
                StatCard(title: "Completed", value: "\(viewModel.completedActionItems)", systemImage: "checkmark.seal")
            }
            .buttonStyle(.plain)

            Button {
                onSelectActionItems(.overdue)
            } label: {
                StatCard(title: "Overdue", value: "\(viewModel.overdueActionItems)", systemImage: "clock.badge.exclamationmark")
            }
            .buttonStyle(.plain)
        }
    }

    private func recoveryNoticeCard(_ notice: String) -> some View {
        CardView {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.title3)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Data Recovery Notice")
                        .font(.subheadline.bold())

                    Text(notice)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Button("Dismiss") {
                        viewModel.dismissRecoveryNotice()
                    }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
                }
            }
        }
    }
}
