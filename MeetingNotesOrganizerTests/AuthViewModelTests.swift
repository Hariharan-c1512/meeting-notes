import XCTest
@testable import MeetingNotesOrganizer

// MARK: - Auth View Model Tests

/// Unit test suite verifying biometric fallback, registration, login validation, logout, and account reset.
@MainActor
final class AuthViewModelTests: XCTestCase {
    // MARK: - Properties

    private var temporaryImageURL: URL = URL(fileURLWithPath: "")
    private var temporaryProfileURL: URL = URL(fileURLWithPath: "")
    private var localAuthService: LocalAuthService = LocalAuthService()
    private var profileImageService: ProfileImageService = ProfileImageService()
    private var userProfileService: UserProfileService = UserProfileService()

    // MARK: - Setup & Teardown

    override func setUp() async throws {
        let uniqueID = UUID().uuidString
        temporaryImageURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("auth_tests_avatar_\(uniqueID).dat")
        temporaryProfileURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("auth_tests_profile_\(uniqueID).json")
        localAuthService = LocalAuthService(service: "com.example.MeetingNotesOrganizer.authtests.\(uniqueID)")
        profileImageService = ProfileImageService(fileURL: temporaryImageURL)
        userProfileService = UserProfileService(fileURL: temporaryProfileURL)
    }

    override func tearDown() async throws {
        localAuthService.resetAccount()
        profileImageService.removeImageData()
        userProfileService.removeProfile()
    }

    // MARK: - Test Cases

    /// Verifies successful Face ID authenticates immediately without showing manual fallback.
    func testBiometricSuccessAuthenticatesUser() async {
        let viewModel = makeAuthViewModel(biometricResult: .success)

        await viewModel.authenticateAtLaunch()

        XCTAssertTrue(viewModel.isAuthenticated)
        XCTAssertFalse(viewModel.isBiometricFallbackVisible)
        XCTAssertNil(viewModel.errorMessage)
    }

    /// Verifies failed or unavailable biometrics reveals the fallback form defaulting to Create Account when no account exists.
    func testBiometricFailureShowsCreateAccountWhenNoAccountExists() async {
        let viewModel = makeAuthViewModel(biometricResult: .unavailable("Face ID not enrolled."))

        await viewModel.authenticateAtLaunch()

        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertTrue(viewModel.isBiometricFallbackVisible)
        XCTAssertEqual(viewModel.authMode, .register)
        XCTAssertEqual(viewModel.errorMessage, "Face ID not enrolled.")
    }

    /// Verifies login validation rules and unregistered-account detection with registration suggestion.
    func testManualLoginValidationAndUnregisteredAccountSuggestion() {
        let viewModel = makeAuthViewModel(biometricResult: .unavailable(""))
        viewModel.switchAuthMode(to: .login)

        viewModel.loginWithCredentials()
        XCTAssertEqual(viewModel.errorMessage, "Email and password are required.")
        XCTAssertFalse(viewModel.shouldSuggestRegistration)

        viewModel.email = "invalid-email"
        viewModel.password = "secret123"
        viewModel.loginWithCredentials()
        XCTAssertEqual(viewModel.errorMessage, "Enter a valid email address, for example name@company.com.")
        XCTAssertFalse(viewModel.shouldSuggestRegistration)

        viewModel.email = "user@company.com"
        viewModel.password = "123"
        viewModel.loginWithCredentials()
        XCTAssertEqual(viewModel.errorMessage, "Password must be at least 6 characters.")
        XCTAssertFalse(viewModel.shouldSuggestRegistration)

        // Valid format for an email that has not been registered yet
        viewModel.email = "newuser@company.com"
        viewModel.password = "secret123"
        viewModel.loginWithCredentials()
        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertTrue(viewModel.shouldSuggestRegistration)
        XCTAssertEqual(viewModel.errorMessage, LocalAuthError.accountNotFound.errorDescription)

        viewModel.switchToCreateAccountFromFailedLogin()
        XCTAssertEqual(viewModel.authMode, .register)
        XCTAssertEqual(viewModel.email, "newuser@company.com")
        XCTAssertFalse(viewModel.shouldSuggestRegistration)
    }

    /// Verifies registration validation, profile creation, duplicate prevention, logout, wrong password, and login.
    func testRegisterLoginWrongPasswordAndLogout() {
        let viewModel = makeAuthViewModel(biometricResult: .unavailable(""))

        // Registration validation checks
        viewModel.email = "Taylor@Company.com"
        viewModel.password = "pass1234"
        viewModel.confirmPassword = "pass1234"
        viewModel.registerAccount()
        XCTAssertEqual(viewModel.errorMessage, "Full name is required.")
        XCTAssertFalse(viewModel.isAuthenticated)

        viewModel.fullName = "Taylor Reed"
        viewModel.organization = "Acme Corp"
        viewModel.department = "Engineering"
        viewModel.role = "Staff Engineer"
        viewModel.confirmPassword = "mismatch"
        viewModel.registerAccount()
        XCTAssertEqual(viewModel.errorMessage, "Passwords do not match.")
        XCTAssertFalse(viewModel.isAuthenticated)

        // Successful account creation
        viewModel.confirmPassword = "pass1234"
        viewModel.registerAccount()
        XCTAssertTrue(viewModel.isAuthenticated)
        XCTAssertEqual(viewModel.currentUserEmail, "taylor@company.com")
        XCTAssertEqual(viewModel.userProfile.fullName, "Taylor Reed")
        XCTAssertEqual(viewModel.userProfile.organization, "Acme Corp")
        XCTAssertEqual(viewModel.userProfile.department, "Engineering")
        XCTAssertTrue(viewModel.hasRegisteredAccount)

        // Logging out returns to Log In mode and clears passwords
        viewModel.logOut()
        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertTrue(viewModel.isBiometricFallbackVisible)
        XCTAssertEqual(viewModel.authMode, .login)
        XCTAssertTrue(viewModel.password.isEmpty)

        // Duplicate registration with the same email is rejected
        viewModel.switchAuthMode(to: .register)
        viewModel.fullName = "Taylor Reed"
        viewModel.email = "taylor@company.com"
        viewModel.password = "pass1234"
        viewModel.confirmPassword = "pass1234"
        viewModel.registerAccount()
        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertEqual(viewModel.errorMessage, LocalAuthError.accountAlreadyExists.errorDescription)

        // Wrong password is rejected on Log In
        viewModel.switchAuthMode(to: .login)
        viewModel.email = "taylor@company.com"
        viewModel.password = "wrongpass"
        viewModel.loginWithCredentials()
        XCTAssertFalse(viewModel.isAuthenticated)
        XCTAssertFalse(viewModel.shouldSuggestRegistration)
        XCTAssertEqual(viewModel.errorMessage, LocalAuthError.invalidCredentials.errorDescription)

        // Matching credentials succeed
        viewModel.password = "pass1234"
        viewModel.loginWithCredentials()
        XCTAssertTrue(viewModel.isAuthenticated)
        XCTAssertNil(viewModel.errorMessage)
    }

    // MARK: - Helpers

    private func makeAuthViewModel(biometricResult: BiometricResult) -> AuthViewModel {
        AuthViewModel(
            biometricService: MockBiometricService(result: biometricResult),
            localAuthService: localAuthService,
            profileImageService: profileImageService,
            userProfileService: userProfileService
        )
    }
}

// MARK: - Test Doubles

private struct MockBiometricService: BiometricAuthenticating {
    let result: BiometricResult

    func authenticate(reason: String) async -> BiometricResult {
        result
    }
}
