import Combine
import Foundation

// MARK: - Profile View Model

/// Manages profile picture updates, profile details editing, and status feedback for the signed-in user.
@MainActor
final class ProfileViewModel: ObservableObject {
    // MARK: - Published State

    @Published var draftProfile = UserProfile()
    @Published private(set) var isEditingDetails = false
    @Published private(set) var isSavingPhoto = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var statusMessage: String?

    // MARK: - Profile Photo Actions

    /// Validates, downscales, and saves new profile picture bytes on a background thread.
    /// - Parameters:
    ///   - data: Raw image bytes loaded from the photo picker, or nil if loading failed.
    ///   - authViewModel: Shared authentication view model owning the active session profile.
    func applySelectedImageDataAsync(_ data: Data?, using authViewModel: AuthViewModel) async {
        guard let data else {
            statusMessage = nil
            errorMessage = "Could not load the selected image."
            return
        }

        isSavingPhoto = true
        defer { isSavingPhoto = false }

        do {
            try await authViewModel.updateProfileImageInBackground(data)
            errorMessage = nil
            statusMessage = "Profile picture updated."
        } catch {
            statusMessage = nil
            errorMessage = error.localizedDescription
        }
    }

    /// Validates and saves new profile picture bytes via AuthViewModel.
    /// - Parameters:
    ///   - data: Raw image bytes loaded from the photo picker, or nil if loading failed.
    ///   - authViewModel: Shared authentication view model owning the active session profile.
    func applySelectedImageData(_ data: Data?, using authViewModel: AuthViewModel) {
        guard let data else {
            statusMessage = nil
            errorMessage = "Could not load the selected image."
            return
        }

        do {
            try authViewModel.updateProfileImage(data)
            errorMessage = nil
            statusMessage = "Profile picture updated."
        } catch {
            statusMessage = nil
            errorMessage = error.localizedDescription
        }
    }

    /// Reverts the user's profile picture back to the default geometric avatar.
    /// - Parameter authViewModel: Shared authentication view model owning the active session profile.
    func resetToDefaultAvatar(using authViewModel: AuthViewModel) {
        authViewModel.resetProfileImage()
        errorMessage = nil
        statusMessage = "Reverted to default geometric avatar."
    }

    // MARK: - Profile Details Actions

    /// Synchronizes the editable draft from AuthViewModel without entering edit mode.
    func loadDraft(from authViewModel: AuthViewModel) {
        var profile = authViewModel.userProfile
        if profile.email.trimmed.isEmpty, let effectiveEmail = authViewModel.effectiveEmail {
            profile.email = effectiveEmail
        }
        draftProfile = profile
    }

    /// Opens inline editing for the user's profile details.
    func beginEditingDetails(from authViewModel: AuthViewModel) {
        loadDraft(from: authViewModel)
        errorMessage = nil
        statusMessage = nil
        isEditingDetails = true
    }

    /// Discards unsaved changes to profile details and returns to summary view.
    func cancelEditingDetails(from authViewModel: AuthViewModel) {
        loadDraft(from: authViewModel)
        errorMessage = nil
        isEditingDetails = false
    }

    /// Validates and saves profile details via AuthViewModel.
    func saveProfileDetails(using authViewModel: AuthViewModel) {
        let cleaned = draftProfile.trimmed
        if !cleaned.email.isEmpty && !Validators.isValidEmail(cleaned.email) {
            statusMessage = nil
            errorMessage = "Enter a valid email address, for example name@company.com."
            return
        }

        do {
            try authViewModel.updateUserProfile(cleaned)
            draftProfile = cleaned
            isEditingDetails = false
            errorMessage = nil
            statusMessage = "Profile details saved."
        } catch {
            statusMessage = nil
            errorMessage = error.localizedDescription
        }
    }
}
