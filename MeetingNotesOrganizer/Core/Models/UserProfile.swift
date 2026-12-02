import Foundation

// MARK: - User Profile Model

/// Stores customizable profile details for the signed-in user.
struct UserProfile: Codable, Equatable {
    // MARK: - Properties

    var fullName: String
    var email: String
    var role: String
    var organization: String
    var department: String
    var location: String
    var phone: String

    // MARK: - Initialization

    /// Creates a UserProfile with optional fields defaulting to empty strings.
    init(
        fullName: String = "",
        email: String = "",
        role: String = "",
        organization: String = "",
        department: String = "",
        location: String = "",
        phone: String = ""
    ) {
        self.fullName = fullName
        self.email = email
        self.role = role
        self.organization = organization
        self.department = department
        self.location = location
        self.phone = phone
    }

    // MARK: - Computed Helpers

    /// Returns a trimmed copy of all profile fields.
    var trimmed: UserProfile {
        UserProfile(
            fullName: fullName.trimmed,
            email: email.trimmed.lowercased(),
            role: role.trimmed,
            organization: organization.trimmed,
            department: department.trimmed,
            location: location.trimmed,
            phone: phone.trimmed
        )
    }

    /// Concise summary combining role, department, and organization when populated.
    var affiliationSummary: String? {
        let parts = [role.trimmed, department.trimmed, organization.trimmed].filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " • ")
    }

    /// Indicates whether all profile fields are blank.
    var isEmpty: Bool {
        let clean = trimmed
        return clean.fullName.isEmpty
            && clean.email.isEmpty
            && clean.role.isEmpty
            && clean.organization.isEmpty
            && clean.department.isEmpty
            && clean.location.isEmpty
            && clean.phone.isEmpty
    }
}
