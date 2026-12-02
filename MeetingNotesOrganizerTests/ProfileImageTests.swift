import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import MeetingNotesOrganizer

// MARK: - Profile Image Tests

/// Unit test suite verifying profile image persistence, validation, and AuthViewModel/ProfileViewModel integration.
@MainActor
final class ProfileImageTests: XCTestCase {
    // MARK: - Properties

    private var temporaryImageURL: URL = URL(fileURLWithPath: "")
    private var temporaryProfileURL: URL = URL(fileURLWithPath: "")
    private var uniqueKeychainService = ""
    private var localAuthService: LocalAuthService = LocalAuthService()
    private var profileImageService: ProfileImageService = ProfileImageService()
    private var userProfileService: UserProfileService = UserProfileService()

    // MARK: - Setup & Teardown

    override func setUp() async throws {
        let uniqueID = UUID().uuidString
        temporaryImageURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("test_profile_avatar_\(uniqueID).dat")
        temporaryProfileURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("test_user_profile_\(uniqueID).json")
        uniqueKeychainService = "com.example.MeetingNotesOrganizer.tests.\(uniqueID)"
        localAuthService = LocalAuthService(service: uniqueKeychainService)
        profileImageService = ProfileImageService(fileURL: temporaryImageURL)
        userProfileService = UserProfileService(fileURL: temporaryProfileURL)
    }

    override func tearDown() async throws {
        localAuthService.resetAccount()
        profileImageService.removeImageData()
        userProfileService.removeProfile()
    }

    // MARK: - Service Tests

    /// Verifies that no image data is returned before a custom profile picture is saved.
    func testLoadImageDataReturnsNilInitially() {
        XCTAssertNil(profileImageService.loadImageData())
    }

    /// Verifies saving, loading, and removing valid PNG image bytes.
    func testSaveLoadAndRemoveValidImageData() throws {
        let samplePNG = try makeSamplePNGData()

        try profileImageService.saveImageData(samplePNG)
        let loaded = profileImageService.loadImageData()
        XCTAssertEqual(loaded, samplePNG)

        profileImageService.removeImageData()
        XCTAssertNil(profileImageService.loadImageData())
    }

    /// Verifies that empty or corrupted bytes are rejected with invalidImageData.
    func testSaveInvalidImageDataThrows() {
        XCTAssertThrowsError(try profileImageService.saveImageData(Data()))
        XCTAssertThrowsError(try profileImageService.saveImageData(Data("not-an-image".utf8)))
        XCTAssertNil(profileImageService.loadImageData())
    }

    // MARK: - ViewModel Integration Tests

    /// Verifies login tracks the user's normalized email and supports profile picture updates and resets.
    func testAuthViewModelTracksUserAndProfilePicture() throws {
        let authViewModel = AuthViewModel(
            biometricService: StubBiometricService(result: .unavailable("Not available")),
            localAuthService: localAuthService,
            profileImageService: profileImageService,
            userProfileService: userProfileService
        )

        XCTAssertNil(authViewModel.currentUserEmail)
        XCTAssertFalse(authViewModel.hasCustomProfileImage)
        XCTAssertEqual(authViewModel.signedInDisplayLabel, "Face ID Account")

        authViewModel.fullName = "Alex Morgan"
        authViewModel.email = "  Alex.Morgan@Company.com "
        authViewModel.password = "secret123"
        authViewModel.confirmPassword = "secret123"
        authViewModel.registerAccount()

        XCTAssertTrue(authViewModel.isAuthenticated)
        XCTAssertEqual(authViewModel.currentUserEmail, "alex.morgan@company.com")
        XCTAssertEqual(authViewModel.signedInDisplayLabel, "Alex Morgan")

        let samplePNG = try makeSamplePNGData()
        let profileViewModel = ProfileViewModel()
        profileViewModel.applySelectedImageData(samplePNG, using: authViewModel)

        XCTAssertTrue(authViewModel.hasCustomProfileImage)
        XCTAssertEqual(authViewModel.profileImageData, samplePNG)
        XCTAssertNil(profileViewModel.errorMessage)
        XCTAssertEqual(profileViewModel.statusMessage, "Profile picture updated.")

        profileViewModel.resetToDefaultAvatar(using: authViewModel)
        XCTAssertFalse(authViewModel.hasCustomProfileImage)
        XCTAssertNil(authViewModel.profileImageData)
        XCTAssertEqual(profileViewModel.statusMessage, "Reverted to default geometric avatar.")
    }

    /// Verifies resetAccount clears both saved credentials and any custom profile picture.
    func testResetAccountClearsProfileImageAndEmail() throws {
        let authViewModel = AuthViewModel(
            biometricService: StubBiometricService(result: .unavailable("Not available")),
            localAuthService: localAuthService,
            profileImageService: profileImageService,
            userProfileService: userProfileService
        )

        authViewModel.fullName = "User"
        authViewModel.email = "user@company.com"
        authViewModel.password = "secret123"
        authViewModel.confirmPassword = "secret123"
        authViewModel.registerAccount()
        try authViewModel.updateProfileImage(try makeSamplePNGData())

        authViewModel.resetAccount()

        XCTAssertNil(authViewModel.currentUserEmail)
        XCTAssertNil(authViewModel.profileImageData)
        XCTAssertNil(profileImageService.loadImageData())
        XCTAssertNil(localAuthService.savedEmail())
    }

    /// Verifies that images larger than 512 px are downscaled before saving to disk.
    func testLargeImageIsDownscaledBeforeSaving() throws {
        let largePNG = try makeSamplePNGData(size: 1024)
        try profileImageService.saveImageData(largePNG)

        let loadedData = try XCTUnwrap(profileImageService.loadImageData())
        let source = try XCTUnwrap(CGImageSourceCreateWithData(loadedData as CFData, nil))
        let decodedImage = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))

        XCTAssertLessThanOrEqual(decodedImage.width, ProfileImageService.maxPixelDimension)
        XCTAssertLessThanOrEqual(decodedImage.height, ProfileImageService.maxPixelDimension)
    }

    /// Verifies saving, validating, and resetting profile details (name, email, role, organization, department).
    func testProfileViewModelSavesAndValidatesUserDetails() throws {
        let authViewModel = AuthViewModel(
            biometricService: StubBiometricService(result: .unavailable("Not available")),
            localAuthService: localAuthService,
            profileImageService: profileImageService,
            userProfileService: userProfileService
        )
        let profileViewModel = ProfileViewModel()
        profileViewModel.beginEditingDetails(from: authViewModel)

        profileViewModel.draftProfile.fullName = "  Priya Nair  "
        profileViewModel.draftProfile.email = "invalid-email"
        profileViewModel.saveProfileDetails(using: authViewModel)

        XCTAssertTrue(profileViewModel.isEditingDetails)
        XCTAssertEqual(profileViewModel.errorMessage, "Enter a valid email address, for example name@company.com.")

        profileViewModel.draftProfile.email = "Priya.Nair@Acme.org"
        profileViewModel.draftProfile.role = "Engineering Manager"
        profileViewModel.draftProfile.organization = "Acme Corp"
        profileViewModel.draftProfile.department = "Platform"
        profileViewModel.draftProfile.location = "Bengaluru"
        profileViewModel.draftProfile.phone = "+91 98765 43210"
        profileViewModel.saveProfileDetails(using: authViewModel)

        XCTAssertFalse(profileViewModel.isEditingDetails)
        XCTAssertNil(profileViewModel.errorMessage)
        XCTAssertEqual(profileViewModel.statusMessage, "Profile details saved.")
        XCTAssertEqual(authViewModel.signedInDisplayLabel, "Priya Nair")
        XCTAssertEqual(authViewModel.effectiveEmail, "priya.nair@acme.org")
        XCTAssertEqual(authViewModel.userProfile.affiliationSummary, "Engineering Manager • Platform • Acme Corp")

        // Verify persistence across UserProfileService reloads
        let reloaded = userProfileService.loadProfile()
        XCTAssertEqual(reloaded.fullName, "Priya Nair")
        XCTAssertEqual(reloaded.organization, "Acme Corp")
        XCTAssertEqual(reloaded.department, "Platform")

        authViewModel.resetAccount()
        XCTAssertTrue(authViewModel.userProfile.isEmpty)
        XCTAssertTrue(userProfileService.loadProfile().isEmpty)
    }

    /// Verifies background image processing saves asynchronously and cleans up properly.
    func testBackgroundImageSaveAndMultiAccountPathIsolation() async throws {
        let pngData = try makeSamplePNGData()
        let authViewModel = AuthViewModel(
            biometricService: StubBiometricService(result: .unavailable("Not available")),
            localAuthService: localAuthService,
            profileImageService: profileImageService,
            userProfileService: userProfileService
        )
        let profileViewModel = ProfileViewModel()
        await profileViewModel.applySelectedImageDataAsync(pngData, using: authViewModel)

        XCTAssertFalse(profileViewModel.isSavingPhoto)
        XCTAssertEqual(authViewModel.profileImageData, pngData)
        XCTAssertEqual(profileViewModel.statusMessage, "Profile picture updated.")

        // Verify unscoped services generate distinct per-account file URLs
        let sharedImageService = ProfileImageService()
        let sharedProfileService = UserProfileService()
        XCTAssertNotEqual(
            sharedImageService.fileURL(for: "alice@company.com"),
            sharedImageService.fileURL(for: "bob@company.com")
        )
        XCTAssertNotEqual(
            sharedProfileService.fileURL(for: "alice@company.com"),
            sharedProfileService.fileURL(for: "bob@company.com")
        )
    }

    // MARK: - Helpers

    private func makeSamplePNGData(size: Int = 4) throws -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = context.makeImage() else {
            XCTFail("Unable to create sample CGImage.")
            return Data()
        }

        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            XCTFail("Unable to create PNG image destination.")
            return Data()
        }

        CGImageDestinationAddImage(destination, cgImage, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return mutableData as Data
    }
}

// MARK: - Test Doubles

private struct StubBiometricService: BiometricAuthenticating {
    let result: BiometricResult

    func authenticate(reason: String) async -> BiometricResult {
        result
    }
}
