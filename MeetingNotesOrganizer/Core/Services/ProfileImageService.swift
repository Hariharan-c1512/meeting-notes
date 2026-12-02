import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Profile Image Error

/// Errors returned when validating or persisting the logged-in user's profile picture.
enum ProfileImageError: LocalizedError {
    case invalidImageData
    case persistenceFailed

    var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return "The selected file could not be read as a valid image."
        case .persistenceFailed:
            return "Could not save the profile picture to disk."
        }
    }
}

// MARK: - Profile Image Service

/// Persists and loads an optional custom profile picture per account.
/// Large images are downscaled to at most 512 px on a background task; when unset, UI displays DefaultProfileAvatar.
struct ProfileImageService {
    // MARK: - Constants

    static let maxPixelDimension = 512

    // MARK: - Properties

    private let customFileURL: URL?

    // MARK: - Initialization

    /// Creates a ProfileImageService using an optional fixed file destination.
    /// - Parameter fileURL: Fixed storage path (useful for unit tests). When nil, paths are scoped per user email in Documents.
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
            return documentsDirectory.appendingPathComponent("profile_avatar_\(hashPrefix).dat")
        }
        return documentsDirectory.appendingPathComponent("profile_avatar.dat")
    }

    // MARK: - Storage Operations

    /// Loads custom profile picture bytes from disk for the given account, or nil if using the default avatar.
    func loadImageData(for email: String? = nil) -> Data? {
        let targetURL = fileURL(for: email)
        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            return nil
        }
        return try? Data(contentsOf: targetURL)
    }

    /// Validates, downscales if larger than 512 px, and persists custom profile picture bytes to disk.
    /// - Parameters:
    ///   - data: Encoded image bytes (PNG, JPEG, HEIC, etc.).
    ///   - email: Optional account email used to scope the avatar file.
    /// - Returns: The stored (possibly downscaled) image bytes.
    @discardableResult
    func saveImageData(_ data: Data, for email: String? = nil) throws -> Data {
        let payloadToStore = try Self.validateAndDownscale(data)
        let targetURL = fileURL(for: email)

        do {
            try payloadToStore.write(to: targetURL, options: [.atomic])
            return payloadToStore
        } catch {
            throw ProfileImageError.persistenceFailed
        }
    }

    /// Validates, downscales, and persists image data on a background utility thread without blocking the main actor.
    func saveImageDataInBackground(_ data: Data, for email: String? = nil) async throws -> Data {
        let serviceCopy = self
        return try await Task.detached(priority: .userInitiated) {
            try serviceCopy.saveImageData(data, for: email)
        }.value
    }

    /// Deletes any custom profile picture from disk for the given account so the default avatar is used.
    func removeImageData(for email: String? = nil) {
        let targetURL = fileURL(for: email)
        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            return
        }
        try? FileManager.default.removeItem(at: targetURL)
    }

    // MARK: - Validation & Downscaling

    private static func validateAndDownscale(_ data: Data) throws -> Data {
        guard !data.isEmpty,
              let imageSource = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(imageSource) > 0,
              let originalImage = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            throw ProfileImageError.invalidImageData
        }

        let maxDimension = max(originalImage.width, originalImage.height)
        guard maxDimension > maxPixelDimension else {
            return data
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelDimension
        ]

        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary) else {
            return data
        }

        let outputData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            outputData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return data
        }

        let compressionOptions: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85]
        CGImageDestinationAddImage(destination, thumbnail, compressionOptions as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return data
        }

        return outputData as Data
    }
}
