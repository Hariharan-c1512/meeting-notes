import PDFKit
import SwiftUI

#if canImport(UIKit)
import UIKit

// MARK: - Cross-Platform PDF Document View (UIKit)

/// Displays a rendered PDF file inside SwiftUI on iOS, iPadOS, and Mac Catalyst.
struct PDFDocumentView: UIViewRepresentable {
    // MARK: - Properties

    let url: URL

    // MARK: - UIViewRepresentable

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.document = PDFDocument(url: url)
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document?.documentURL != url {
            uiView.document = PDFDocument(url: url)
        }
    }
}
#elseif canImport(AppKit)
import AppKit

// MARK: - Cross-Platform PDF Document View (AppKit)

/// Displays a rendered PDF file inside SwiftUI on native macOS.
struct PDFDocumentView: NSViewRepresentable {
    // MARK: - Properties

    let url: URL

    // MARK: - NSViewRepresentable

    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.document = PDFDocument(url: url)
        return pdfView
    }

    func updateNSView(_ nsView: PDFView, context: Context) {
        if nsView.document?.documentURL != url {
            nsView.document = PDFDocument(url: url)
        }
    }
}
#endif
