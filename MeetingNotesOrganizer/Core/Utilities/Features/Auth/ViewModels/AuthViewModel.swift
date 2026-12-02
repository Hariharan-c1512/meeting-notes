import Combine
import Foundation

// MARK: - Authentication View Model

/// Controls launch authentication: Face ID first, with manual Log In and Create Account flows backed by Keychain.
@MainActor
final class AuthViewModel: ObservableObject {
    // MARK: - Published State

    @Published private(set) var isAuthenticated = false
    @Published private(set) var isBiometricFallbackVisible = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var shouldSuggestRegistration = false
    @Published private(set) var currentUserEmail: String?
    @Published private(set) var profileImageData: Data?
    @Published private(set) var userProfile: UserProfile
    @Published var authMode: AuthMode
    @Published var email = ""
    @Published var password = ""
    @Published var confirmPassword = ""
    @Published var fullName = ""
    @Published var role = ""
    @Published var organization = ""
    @Published var department = ""

    // MARK: - Dependencies

    private let biometricService: BiometricAuthenticating
    private let localAuthService: LocalAuthService
    private let profileImageService: ProfileImageService
    private let userProfileService: UserProfileService

    // MARK: - Initialization

    /// Initializes AuthViewModel with biometric, local authentication, profile image, and user profile services.
    /// - Parameters:
    ///   - biometricService: Service handling biometric verification.
    ///   - localAuthService: Service handling local Keychain authentication.
    ///   - profileImageService: Service persisting the logged-in user's custom profile picture.
    ///   - userProfileService: Service persisting the logged-in user's profile details.
    init(
        biometricService: BiometricAuthenticating = BiometricService(),
        localAuthService: LocalAuthService = LocalAuthService(),
        profileImageService: ProfileImageService = ProfileImageService(),
        userProfileService: UserProfileService = UserProfileService()
    ) {
        self.biometricService = biometricService
        self.localAuthService = localAuthService
        self.profileImageService = profileImageService
        self.userProfileService = userProfileService

        let savedEmail = localAuthService.savedEmail()
        self.currentUserEmail = savedEmail
        self.profileImageData = profileImageService.loadImageData(for: savedEmail)
        self.authMode = localAuthService.hasRegisteredAccount ? .login : .register

        var loadedProfile = userProfileService.loadProfile(for: savedEmail)
        if loadedProfile.email.isEmpty, let savedEmail {
            loadedProfile.email = savedEmail
        }
        self.userProfile = loadedProfile
    }

    // MARK: - Computed Properties

    /// Indicates whether at least one local account is stored in Keychain.
    var hasRegisteredAccount: Bool {
        localAuthService.hasRegisteredAccount
    }

    /// Effective email address from saved profile details or Keychain login.
    var effectiveEmail: String? {
        let profileEmail = userProfile.email.trimmed
        if !profileEmail.isEmpty {
            return profileEmail
        }
        if let currentUserEmail, !currentUserEmail.isEmpty {
            return currentUserEmail
        }
        return nil
    }

    /// Display label identifying the currently signed-in user (prefers full name, then email, then Face ID fallback).
    var signedInDisplayLabel: String {
        let fullName = userProfile.fullName.trimmed
        if !fullName.isEmpty {
            return fullName
        }
        if let effectiveEmail {
            return effectiveEmail
        }
        return "Face ID Account"
    }

    /// Indicates whether the logged-in user has set a custom profile picture instead of the default avatar.
    var hasCustomProfileImage: Bool {
        profileImageData != nil
    }

    // MARK: - Mode Switching

    /// Switches between Log In and Create Account forms, clearing transient errors and password inputs.
    func switchAuthMode(to mode: AuthMode) {
        authMode = mode
        errorMessage = nil
        shouldSuggestRegistration = false
        password = ""
        confirmPassword = ""
    }

    /// Switches to Create Account mode after a failed login for an unregistered email, keeping the email pre-filled.
    func switchToCreateAccountFromFailedLogin() {
        authMode = .register
        errorMessage = nil
        shouldSuggestRegistration = false
        password = ""
        confirmPassword = ""
    }

    // MARK: - Authentication Actions

    /// Runs Face ID. On success the app opens; otherwise the manual Log In / Create Account form is shown.
    func authenticateAtLaunch() async {
        guard !isAuthenticated else { return }
        errorMessage = nil
        shouldSuggestRegistration = false

        switch await biometricService.authenticate(reason: "Unlock your meeting notes") {
        case .success:
            let savedEmail = localAuthService.savedEmail()
            loadAccountState(for: savedEmail)
            isAuthenticated = true
        case .unavailable(let message), .failed(let message):
            errorMessage = message
            authMode = localAuthService.hasRegisteredAccount ? .login : .register
            isBiometricFallbackVisible = true
        }
    }

    /// Validates the registration form, creates a new Keychain account and user profile, and signs in.
    func registerAccount() {
        if let validationError = validateRegistration() {
            errorMessage = validationError
            return
        }

        let normalizedEmail = email.trimmed.lowercased()
        switch localAuthService.register(email: normalizedEmail, password: password) {
        case .success:
            let newProfile = UserProfile(
                fullName: fullName,
                email: normalizedEmail,
                role: role,
                organization: organization,
                department: department
            ).trimmed

            try? userProfileService.saveProfile(newProfile, for: normalizedEmail)
            userProfile = newProfile
            currentUserEmail = normalizedEmail
            profileImageData = profileImageService.loadImageData(for: normalizedEmail)
            errorMessage = nil
            shouldSuggestRegistration = false
            password = ""
            confirmPassword = ""
            isAuthenticated = true
        case .failure(let error):
            errorMessage = error.localizedDescription
            shouldSuggestRegistration = false
        }
    }

    /// Validates the manual login form, then signs in against registered Keychain accounts.
    func loginWithCredentials() {
        if let validationError = validateLogin() {
            errorMessage = validationError
            shouldSuggestRegistration = false
            return
        }

        switch localAuthService.signIn(email: email, password: password) {
        case .success:
            errorMessage = nil
            shouldSuggestRegistration = false
            let normalizedEmail = email.trimmed.lowercased()
            loadAccountState(for: normalizedEmail)
            password = ""
            isAuthenticated = true
        case .failure(let error):
            errorMessage = error.localizedDescription
            shouldSuggestRegistration = (error == .accountNotFound)
        }
    }

    /// Logs out of the current session, clearing sensitive fields and displaying the manual auth form.
    func logOut() {
        isAuthenticated = false
        password = ""
        confirmPassword = ""
        authMode = localAuthService.hasRegisteredAccount ? .login : .register
        isBiometricFallbackVisible = true
        errorMessage = nil
        shouldSuggestRegistration = false
    }

    /// Clears any saved login credentials, profile details, and custom profile picture, then switches to Create Account.
    func resetAccount() {
        let activeEmail = effectiveEmail
        localAuthService.resetAccount()
        profileImageService.removeImageData(for: activeEmail)
        userProfileService.removeProfile(for: activeEmail)
        currentUserEmail = nil
        profileImageData = nil
        userProfile = UserProfile()
        fullName = ""
        role = ""
        organization = ""
        department = ""
        email = ""
        password = ""
        confirmPassword = ""
        shouldSuggestRegistration = false
        authMode = .register
        errorMessage = "Saved credentials have been reset. Create a new account to continue."
    }

    // MARK: - Profile Picture & Details Actions

    /// Validates and saves a new custom profile picture for the logged-in user.
    /// - Parameter data: Raw image bytes selected by the user.
    func updateProfileImage(_ data: Data) throws {
        let storedData = try profileImageService.saveImageData(data, for: currentUserEmail)
        profileImageData = storedData
    }

    /// Validates, downscales, and saves a new custom profile picture on a background thread.
    /// - Parameter data: Raw image bytes selected by the user.
    func updateProfileImageInBackground(_ data: Data) async throws {
        let storedData = try await profileImageService.saveImageDataInBackground(data, for: currentUserEmail)
        profileImageData = storedData
    }

    /// Removes any custom profile picture so the app reverts to the default geometric avatar.
    func resetProfileImage() {
        profileImageService.removeImageData(for: currentUserEmail)
        profileImageData = nil
    }

    /// Persists updated profile details for the signed-in user.
    /// - Parameter profile: Updated user profile details.
    func updateUserProfile(_ profile: UserProfile) throws {
        let cleaned = profile.trimmed
        try userProfileService.saveProfile(cleaned, for: currentUserEmail)
        userProfile = cleaned
    }

    /// Persists updated profile details on a background thread.
    /// - Parameter profile: Updated user profile details.
    func updateUserProfileInBackground(_ profile: UserProfile) async throws {
        let cleaned = profile.trimmed
        try await userProfileService.saveProfileInBackground(cleaned, for: currentUserEmail)
        userProfile = cleaned
    }

    // MARK: - Account State Helper

    private func loadAccountState(for accountEmail: String?) {
        currentUserEmail = accountEmail
        profileImageData = profileImageService.loadImageData(for: accountEmail)

        var loadedProfile = userProfileService.loadProfile(for: accountEmail)
        if loadedProfile.email.isEmpty, let accountEmail {
            loadedProfile.email = accountEmail
        }
        userProfile = loadedProfile
    }

    // MARK: - Validation

    private func validateLogin() -> String? {
        if email.trimmed.isEmpty || password.isEmpty {
            return "Email and password are required."
        }
        if !Validators.isValidEmail(email) {
            return "Enter a valid email address, for example name@company.com."
        }
        if password.count < 6 {
            return "Password must be at least 6 characters."
        }
        return nil
    }

    private func validateRegistration() -> String? {
        if fullName.trimmed.isEmpty {
            return "Full name is required."
        }
        if let credentialError = validateLogin() {
            return credentialError
        }
        if password != confirmPassword {
            return "Passwords do not match."
        }
        return nil
    }
}
