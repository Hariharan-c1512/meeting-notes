import Foundation

// MARK: - User Profile Error

/// Errors returned when persisting the signed-in user's profile details.
enum UserProfileError: LocalizedError {
    case persistenceFailed

    var errorDescription: String? {
        switch self {
        case .persistenceFailed:
            return "Could not save profile details to disk."
        }
    }
}

// MARK: - User Profile Service

/// Persists and loads per-account profile details as JSON on disk.
struct UserProfileService {
    // MARK: - Properties

    private let customFileURL: URL?

    // MARK: - Initialization

    /// Creates a UserProfileService targeting an optional fixed file destination.
    /// - Parameter fileURL: Fixed storage file URL (useful for unit tests). When nil, paths are scoped per user email in Documents.
    init(fileURL: URL? = nil) {
        self.customFileURL = fileURL
    }

    /// Resolves the storage URL for a given user email (or default fallback when nil).
    func fileURL(for email: String? = nil) -> URL {
        if let customFileURL {
            return customFileURL
        }
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())

        if let email, !email.trimmed.isEmpty {
            let hashPrefix = String(LocalAuthService.hash(email.trimmed.lowercased()).prefix(16))
            return documentsDirectory.appendingPathComponent("user_profile_\(hashPrefix).json")
        }
        return documentsDirectory.appendingPathComponent("user_profile.json")
    }

    // MARK: - Storage Operations

    /// Loads saved profile details for the given email, or returns an empty UserProfile if none exist.
    func loadProfile(for email: String? = nil) -> UserProfile {
        let targetURL = fileURL(for: email)
        guard FileManager.default.fileExists(atPath: targetURL.path),
              let data = try? Data(contentsOf: targetURL),
              let profile = try? JSONDecoder().decode(UserProfile.self, from: data) else {
            return UserProfile()
        }
        return profile
    }

    /// Encodes and atomically saves the user's profile details to disk.
    /// - Parameters:
    ///   - profile: The profile details to persist.
    ///   - email: Optional account email used to scope the profile file.
    func saveProfile(_ profile: UserProfile, for email: String? = nil) throws {
        let targetURL = fileURL(for: email)
        do {
            let data = try JSONEncoder().encode(profile.trimmed)
            try data.write(to: targetURL, options: [.atomic])
        } catch {
            throw UserProfileError.persistenceFailed
        }
    }

    /// Saves profile details on a background utility thread without blocking the main actor.
    func saveProfileInBackground(_ profile: UserProfile, for email: String? = nil) async throws {
        let serviceCopy = self
        try await Task.detached(priority: .userInitiated) {
            try serviceCopy.saveProfile(profile, for: email)
        }.value
    }

    /// Removes persisted profile details from disk for the given account.
    func removeProfile(for email: String? = nil) {
        let targetURL = fileURL(for: email)
        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            return
        }
        try? FileManager.default.removeItem(at: targetURL)
    }
}
