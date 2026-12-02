import CoreTransferable
import Foundation
import UniformTypeIdentifiers

// MARK: - Meeting PDF Document

/// Transferable wrapper enabling native ShareLink export of a meeting's rendered PDF file.
struct MeetingPDFDocument: Transferable {
    // MARK: - Properties

    let meeting: Meeting

    // MARK: - Transferable

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { document in
            let exportedURL = try MeetingPDFExporter.exportPDF(for: document.meeting)
            return SentTransferredFile(exportedURL)
        }
    }
}
