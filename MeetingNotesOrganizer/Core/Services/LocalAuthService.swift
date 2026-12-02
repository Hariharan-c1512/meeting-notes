import CryptoKit
import Foundation
import Security

// MARK: - Local Authentication Error

/// Errors returned by the local manual login and registration flows.
enum LocalAuthError: LocalizedError, Equatable {
    case accountNotFound
    case accountAlreadyExists
    case invalidCredentials

    var errorDescription: String? {
        switch self {
        case .accountNotFound:
            return "No account found for this email. Please create an account first."
        case .accountAlreadyExists:
            return "An account with this email already exists. Please log in instead."
        case .invalidCredentials:
            return "Email or password is incorrect."
        }
    }
}

// MARK: - Local Authentication Service

/// Secure manual authentication service using Keychain storage.
/// Stores normalized email addresses and SHA-256 password hashes in the Keychain.
struct LocalAuthService {
    // MARK: - Properties

    private let service: String
    private let accountsKey = "auth.accounts"
    private let emailAccountKey = "auth.email"
    private let legacyPasswordHashAccountKey = "auth.passwordHash"

    // MARK: - Initialization

    /// Creates a LocalAuthService with the specified Keychain service identifier.
    /// - Parameter service: The Keychain service domain identifier.
    init(service: String = "com.example.MeetingNotesOrganizer.auth") {
        self.service = service
    }

    // MARK: - Account Inspection

    /// Indicates whether at least one local account has been registered.
    var hasRegisteredAccount: Bool {
        !loadAccounts().isEmpty
    }

    /// Returns true if an account exists for the given email address.
    func accountExists(for email: String) -> Bool {
        let normalizedEmail = email.trimmed.lowercased()
        return loadAccounts()[normalizedEmail] != nil
    }

    /// Returns the most recently used normalized email stored in the Keychain, if any.
    func savedEmail() -> String? {
        if let lastEmail = readKeychain(account: emailAccountKey), !lastEmail.isEmpty {
            return lastEmail
        }
        return loadAccounts().keys.sorted().first
    }

    // MARK: - Registration & Sign In

    /// Creates a new local account in the Keychain for the given email and password.
    /// - Parameters:
    ///   - email: User email address.
    ///   - password: User password (hashed with SHA-256 before storage).
    /// - Returns: A Result indicating success or `.accountAlreadyExists`.
    func register(email: String, password: String) -> Result<Void, LocalAuthError> {
        let normalizedEmail = email.trimmed.lowercased()
        var accounts = loadAccounts()

        guard accounts[normalizedEmail] == nil else {
            return .failure(.accountAlreadyExists)
        }

        accounts[normalizedEmail] = Self.hash(password)
        saveAccounts(accounts)
        saveKeychain(account: emailAccountKey, value: normalizedEmail)
        return .success(())
    }

    /// Attempts to sign in with an existing local account stored in the Keychain.
    /// - Parameters:
    ///   - email: The user's entered email.
    ///   - password: The user's entered password.
    /// - Returns: `.success`, `.accountNotFound`, or `.invalidCredentials`.
    func signIn(email: String, password: String) -> Result<Void, LocalAuthError> {
        let normalizedEmail = email.trimmed.lowercased()
        let accounts = loadAccounts()

        guard let storedHash = accounts[normalizedEmail] else {
            return .failure(.accountNotFound)
        }

        guard storedHash == Self.hash(password) else {
            return .failure(.invalidCredentials)
        }

        saveKeychain(account: emailAccountKey, value: normalizedEmail)
        return .success(())
    }

    /// Clears all saved login credentials from the Keychain.
    func resetAccount() {
        deleteKeychain(account: accountsKey)
        deleteKeychain(account: emailAccountKey)
        deleteKeychain(account: legacyPasswordHashAccountKey)
    }

    // MARK: - Hashing Helper

    /// Computes a hexadecimal SHA-256 digest of the provided text string.
    /// - Parameter text: The plain text to hash.
    /// - Returns: A hex-encoded SHA-256 string.
    static func hash(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Keychain Operations

    private func loadAccounts() -> [String: String] {
        if let rawJSON = readKeychain(account: accountsKey),
           let data = rawJSON.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            return decoded
        }

        // Migrate legacy single-account Keychain keys if present
        if let legacyEmail = readKeychain(account: emailAccountKey),
           let legacyHash = readKeychain(account: legacyPasswordHashAccountKey),
           !legacyEmail.isEmpty {
            let migrated = [legacyEmail: legacyHash]
            saveAccounts(migrated)
            deleteKeychain(account: legacyPasswordHashAccountKey)
            return migrated
        }

        return [:]
    }

    private func saveAccounts(_ accounts: [String: String]) {
        guard let data = try? JSONEncoder().encode(accounts),
              let encoded = String(data: data, encoding: .utf8) else {
            return
        }
        saveKeychain(account: accountsKey, value: encoded)
    }

    /// Saves a string value to the Keychain with device-only unlocked accessibility.
    private func saveKeychain(account: String, value: String) {
        deleteKeychain(account: account)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        SecItemAdd(query as CFDictionary, nil)
    }

    /// Reads a string value for the given account key from the Keychain.
    private func readKeychain(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let result = String(data: data, encoding: .utf8) else {
            return nil
        }
        return result
    }

    /// Deletes a Keychain entry for the given account key.
    private func deleteKeychain(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(query as CFDictionary)
    }
}
