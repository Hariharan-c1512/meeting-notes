import SwiftUI

// MARK: - Meeting PDF Preview View

/// Modal sheet that generates a formatted PDF in the background and lets the user preview or share it.
struct MeetingPDFPreviewView: View {
    // MARK: - Properties & State

    let meeting: Meeting
    @Environment(\.dismiss) private var dismiss
    @State private var exportedURL: URL?
    @State private var errorMessage: String?

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Group {
                if let exportedURL {
                    PDFDocumentView(url: exportedURL)
                } else if let errorMessage {
                    EmptyStateView(
                        systemImage: "exclamationmark.triangle",
                        title: "Export Failed",
                        message: errorMessage
                    )
                    .padding()
                } else {
                    ProgressView("Generating PDF…")
                }
            }
            .navigationTitle("PDF Preview")
            .inlineNavigationBarTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
                if let exportedURL {
                    ToolbarItem(placement: .trailingBarItem) {
                        ShareLink(
                            item: exportedURL,
                            preview: SharePreview(meeting.title, image: Image(systemName: "doc.richtext"))
                        ) {
                            Label("Share PDF", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .task {
                await generatePDF()
            }
        }
    }

    // MARK: - Helpers

    private func generatePDF() async {
        do {
            exportedURL = try await MeetingPDFExporter.exportPDFInBackground(for: meeting)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
