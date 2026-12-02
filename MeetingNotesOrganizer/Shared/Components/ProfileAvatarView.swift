import SwiftUI

// MARK: - Profile Avatar View

/// Circular profile picture view that shows the user's custom photo or the default geometric avatar.
struct ProfileAvatarView: View {
    // MARK: - Properties

    let imageData: Data?
    var size: CGFloat = 48

    // MARK: - Body

    var body: some View {
        avatarImage
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(
                Circle()
                    .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            )
            .accessibilityLabel("User profile picture")
    }

    // MARK: - Helpers

    private var avatarImage: Image {
        if let imageData, let customImage = Image(crossPlatformData: imageData) {
            return customImage
        }
        return Image("DefaultProfileAvatar")
    }
}
