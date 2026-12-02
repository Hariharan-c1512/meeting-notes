import SwiftUI

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - Cross-Platform Image Helpers

extension Image {
    /// Creates a SwiftUI Image from encoded image bytes across both iOS and macOS.
    /// - Parameter data: Raw PNG, JPEG, or HEIC image bytes.
    init?(crossPlatformData data: Data) {
        #if os(iOS)
        guard let uiImage = UIImage(data: data) else { return nil }
        self.init(uiImage: uiImage)
        #elseif os(macOS)
        guard let nsImage = NSImage(data: data) else { return nil }
        self.init(nsImage: nsImage)
        #else
        return nil
        #endif
    }
}
