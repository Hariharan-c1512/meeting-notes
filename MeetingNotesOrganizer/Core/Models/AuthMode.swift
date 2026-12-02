import Foundation

// MARK: - Authentication Mode

/// Switches between signing in to an existing account and registering a new local account.
enum AuthMode: String, CaseIterable, Identifiable {
    case login = "Log In"
    case register = "Create Account"

    // MARK: - Identifiable

    var id: String { rawValue }
}
