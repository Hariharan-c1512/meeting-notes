import PhotosUI
import SwiftUI

// MARK: - Profile View

/// Modal sheet allowing the signed-in user to view and customize their profile picture and account details.
struct ProfileView: View {
    // MARK: - Environment & State

    @EnvironmentObject private var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = ProfileViewModel()
    @State private var selectedPhotoItem: PhotosPickerItem?

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    profileHeader
                    avatarActionsCard
                    profileDetailsCard

                    if let errorMessage = viewModel.errorMessage {
                        feedbackText(errorMessage, color: .red)
                    } else if let statusMessage = viewModel.statusMessage {
                        feedbackText(statusMessage, color: .secondary)
                    }

                    Button("Log Out", role: .destructive) {
                        dismiss()
                        authViewModel.logOut()
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
                }
                .padding()
            }
            .navigationTitle("Profile")
            .inlineNavigationBarTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                viewModel.loadDraft(from: authViewModel)
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    let data = try? await newItem.loadTransferable(type: Data.self)
                    await viewModel.applySelectedImageDataAsync(data, using: authViewModel)
                }
            }
        }
    }

    // MARK: - Subviews

    private var profileHeader: some View {
        VStack(spacing: 10) {
            ProfileAvatarView(imageData: authViewModel.profileImageData, size: 112)
                .padding(.top, 8)

            VStack(spacing: 4) {
                Text(authViewModel.signedInDisplayLabel)
                    .font(.title3.bold())

                if let affiliation = authViewModel.userProfile.affiliationSummary {
                    Text(affiliation)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else {
                    Text("Signed in")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let email = authViewModel.effectiveEmail,
                   email != authViewModel.signedInDisplayLabel {
                    Text(email)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var avatarActionsCard: some View {
        let isSavingPhoto = viewModel.isSavingPhoto

        return CardView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Profile Picture")
                    .font(.subheadline.bold())

                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    if isSavingPhoto {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("Choose Photo", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSavingPhoto)

                if authViewModel.hasCustomProfileImage {
                    Button {
                        viewModel.resetToDefaultAvatar(using: authViewModel)
                    } label: {
                        Label("Use Default Geometric Icon", systemImage: "person.crop.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var profileDetailsCard: some View {
        CardView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Profile Details")
                        .font(.subheadline.bold())

                    Spacer()

                    if !viewModel.isEditingDetails {
                        Button("Edit") {
                            viewModel.beginEditingDetails(from: authViewModel)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }

                if viewModel.isEditingDetails {
                    profileEditFields
                } else {
                    profileSummaryRows
                }
            }
        }
    }

    private var profileSummaryRows: some View {
        let profile = authViewModel.userProfile
        let emailDisplay = authViewModel.effectiveEmail ?? ""

        return VStack(alignment: .leading, spacing: 10) {
            detailRow(label: "Name", value: profile.fullName, systemImage: "person.text.rectangle")
            Divider()
            detailRow(label: "Email", value: emailDisplay, systemImage: "envelope")
            Divider()
            detailRow(label: "Role / Title", value: profile.role, systemImage: "briefcase")
            Divider()
            detailRow(label: "Organization", value: profile.organization, systemImage: "building.2")
            Divider()
            detailRow(label: "Department", value: profile.department, systemImage: "person.3")
            Divider()
            detailRow(label: "Location", value: profile.location, systemImage: "mappin.and.ellipse")
            Divider()
            detailRow(label: "Phone", value: profile.phone, systemImage: "phone")
        }
    }

    private var profileEditFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            editableField("Full Name", text: $viewModel.draftProfile.fullName)
            editableField("Email", text: $viewModel.draftProfile.email, isEmail: true)
            editableField("Role / Title", text: $viewModel.draftProfile.role)
            editableField("Organization", text: $viewModel.draftProfile.organization)
            editableField("Department", text: $viewModel.draftProfile.department)
            editableField("Location", text: $viewModel.draftProfile.location)
            editableField("Phone", text: $viewModel.draftProfile.phone)

            HStack(spacing: 12) {
                Button("Cancel") {
                    viewModel.cancelEditingDetails(from: authViewModel)
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

                Button("Save") {
                    viewModel.saveProfileDetails(using: authViewModel)
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 4)
        }
    }

    private func detailRow(label: String, value: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.tint)
                .frame(width: 20)

            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value.isEmpty ? "Not set" : value)
                .font(.subheadline.weight(value.isEmpty ? .regular : .medium))
                .foregroundStyle(value.isEmpty ? .tertiary : .primary)
                .multilineTextAlignment(.trailing)
        }
    }

    @ViewBuilder
    private func editableField(_ placeholder: String, text: Binding<String>, isEmail: Bool = false) -> some View {
        if isEmail {
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .emailInputConfiguration()
                .autocorrectionDisabled()
        } else {
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func feedbackText(_ message: String, color: Color) -> some View {
        Text(message)
            .font(.footnote)
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
    }
}
