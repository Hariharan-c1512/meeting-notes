import SwiftUI

// MARK: - Action Items View

/// Dedicated screen listing action items across all meetings with filter chips, search, and status updates.
struct ActionItemsView: View {
    // MARK: - Properties & State

    @Binding var externalFilter: ActionItemFilter
    @StateObject private var viewModel: ActionItemsViewModel
    private let store: MeetingStore

    // MARK: - Initialization

    /// Initializes ActionItemsView with the shared MeetingStore and filter binding.
    /// - Parameters:
    ///   - store: Shared meeting data store.
    ///   - externalFilter: Filter selection shared with Dashboard quick links.
    init(store: MeetingStore, externalFilter: Binding<ActionItemFilter>) {
        self.store = store
        self._externalFilter = externalFilter
        _viewModel = StateObject(wrappedValue: ActionItemsViewModel(store: store))
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            Picker("Filter", selection: $viewModel.selectedFilter) {
                ForEach(ActionItemFilter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .padding([.horizontal, .top])

            if viewModel.filteredEntries.isEmpty {
                Spacer()
                EmptyStateView(
                    systemImage: "checklist",
                    title: "No matching action items",
                    message: "Action items from your meetings will appear here."
                )
                .padding()
                Spacer()
            } else {
                List {
                    ForEach(viewModel.filteredEntries) { entry in
                        actionItemRow(entry)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Action Items")
        .inlineNavigationBarTitle()
        .searchable(text: $viewModel.searchText, prompt: "Search item, owner, or meeting")
        .onAppear {
            viewModel.selectedFilter = externalFilter
        }
        .onChange(of: externalFilter) { _, newFilter in
            viewModel.selectedFilter = newFilter
        }
        .onChange(of: viewModel.selectedFilter) { _, newFilter in
            externalFilter = newFilter
        }
        .navigationDestination(for: UUID.self) { meetingID in
            MeetingDetailView(meetingID: meetingID, store: store)
        }
    }

    // MARK: - Subviews

    private func actionItemRow(_ entry: ActionItemEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                NavigationLink(value: entry.meeting.id) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.item.description)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text(entry.meeting.title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                statusMenu(for: entry)
            }

            HStack(spacing: 12) {
                Label(entry.item.owner, systemImage: "person")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let dueDate = entry.item.dueDate {
                    Label(dueDate.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                        .font(.caption)
                        .foregroundStyle(entry.item.isOverdue ? .red : .secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func statusMenu(for entry: ActionItemEntry) -> some View {
        Menu {
            ForEach(ActionStatus.allCases) { status in
                Button(status.rawValue) {
                    viewModel.updateStatus(of: entry, to: status)
                }
            }
        } label: {
            StatusBadge(status: entry.item.status)
        }
    }
}
