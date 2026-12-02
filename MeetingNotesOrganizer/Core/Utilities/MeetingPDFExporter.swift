import CoreGraphics
import CoreText
import Foundation

// MARK: - PDF Export Error

/// Errors thrown when rendering or saving a meeting PDF document.
enum MeetingPDFExportError: LocalizedError {
    case contextCreationFailed
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .contextCreationFailed:
            return "Unable to initialize the PDF renderer."
        case .writeFailed:
            return "Unable to save the exported PDF file."
        }
    }
}

// MARK: - Meeting PDF Exporter

/// Renders formatted, multi-page US Letter PDF documents for recorded meetings using CoreGraphics and CoreText.
enum MeetingPDFExporter {
    // MARK: - Layout Constants

    private static let pageWidth: CGFloat = 612
    private static let pageHeight: CGFloat = 792
    private static let horizontalMargin: CGFloat = 48
    private static let topMargin: CGFloat = 54
    private static let bottomMargin: CGFloat = 54

    // MARK: - Colors & Fonts

    private static var brandBlueColor: CGColor {
        CGColor(srgbRed: 0.07, green: 0.25, blue: 0.60, alpha: 1.0)
    }

    private static var accentBlueColor: CGColor {
        CGColor(srgbRed: 0.12, green: 0.44, blue: 0.91, alpha: 1.0)
    }

    private static var primaryTextColor: CGColor {
        CGColor(srgbRed: 0.11, green: 0.12, blue: 0.15, alpha: 1.0)
    }

    private static var secondaryTextColor: CGColor {
        CGColor(srgbRed: 0.40, green: 0.43, blue: 0.48, alpha: 1.0)
    }

    private static var overdueRedColor: CGColor {
        CGColor(srgbRed: 0.78, green: 0.16, blue: 0.16, alpha: 1.0)
    }

    private static var dividerColor: CGColor {
        CGColor(srgbRed: 0.86, green: 0.88, blue: 0.92, alpha: 1.0)
    }

    // MARK: - Public API

    /// Renders a multi-page PDF into raw Data for the given meeting.
    /// - Parameter meeting: The meeting record to format.
    /// - Returns: Valid PDF file bytes.
    static func renderPDFData(for meeting: Meeting) throws -> Data {
        let attributedContent = buildAttributedDocument(for: meeting)
        let framesetter = CTFramesetterCreateWithAttributedString(attributedContent)

        let pdfData = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)

        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw MeetingPDFExportError.contextCreationFailed
        }

        let totalLength = attributedContent.length
        var currentIndex = 0
        var pageNumber = 1

        repeat {
            context.beginPDFPage(nil)

            let topOffset: CGFloat = pageNumber == 1 ? 18 : 0
            drawPageChrome(context: context, pageNumber: pageNumber)

            let textRect = CGRect(
                x: horizontalMargin,
                y: bottomMargin,
                width: pageWidth - (horizontalMargin * 2),
                height: pageHeight - topMargin - bottomMargin - topOffset
            )
            let framePath = CGPath(rect: textRect, transform: nil)
            let range = CFRange(location: currentIndex, length: 0)
            let frame = CTFramesetterCreateFrame(framesetter, range, framePath, nil)

            CTFrameDraw(frame, context)

            let visibleRange = CTFrameGetVisibleStringRange(frame)
            currentIndex += max(visibleRange.length, 1)
            pageNumber += 1

            context.endPDFPage()
        } while currentIndex < totalLength

        context.closePDF()
        return pdfData as Data
    }

    /// Exports the formatted PDF to a file URL inside the given directory (defaults to temporaryDirectory).
    /// - Parameters:
    ///   - meeting: The meeting record to export.
    ///   - directory: Destination folder for the generated `.pdf` file.
    /// - Returns: File URL of the saved PDF.
    static func exportPDF(for meeting: Meeting, directory: URL? = nil) throws -> URL {
        let data = try renderPDFData(for: meeting)
        let targetDirectory = directory ?? FileManager.default.temporaryDirectory
        let fileURL = targetDirectory.appendingPathComponent(sanitizedFilename(for: meeting))

        do {
            try data.write(to: fileURL, options: [.atomic])
            return fileURL
        } catch {
            throw MeetingPDFExportError.writeFailed
        }
    }

    /// Exports the formatted PDF on a background thread without blocking the main actor.
    static func exportPDFInBackground(for meeting: Meeting, directory: URL? = nil) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            try exportPDF(for: meeting, directory: directory)
        }.value
    }

    // MARK: - Filename Helper

    /// Produces a clean `.pdf` filename derived from the meeting title.
    static func sanitizedFilename(for meeting: Meeting) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let words = meeting.title.trimmed
            .components(separatedBy: allowed.inverted)
            .filter { !$0.isEmpty }
        let baseName = words.isEmpty ? "Meeting_Notes" : words.joined(separator: "_")
        return "\(baseName).pdf"
    }

    // MARK: - Page Chrome

    private static func drawPageChrome(context: CGContext, pageNumber: Int) {
        if pageNumber == 1 {
            context.setFillColor(accentBlueColor)
            context.fill(CGRect(x: horizontalMargin, y: pageHeight - topMargin + 8, width: pageWidth - (horizontalMargin * 2), height: 3))
        }

        context.setStrokeColor(dividerColor)
        context.setLineWidth(0.75)
        context.move(to: CGPoint(x: horizontalMargin, y: bottomMargin - 12))
        context.addLine(to: CGPoint(x: pageWidth - horizontalMargin, y: bottomMargin - 12))
        context.strokePath()

        let footerFont = CTFontCreateWithName("HelveticaNeue" as CFString, 9, nil)
        let footerAttrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): footerFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): secondaryTextColor
        ]

        let leftText = "Meeting Notes Organizer  •  Exported \(Date().formatted(date: .abbreviated, time: .shortened))"
        let leftLine = CTLineCreateWithAttributedString(NSAttributedString(string: leftText, attributes: footerAttrs))
        context.textPosition = CGPoint(x: horizontalMargin, y: bottomMargin - 28)
        CTLineDraw(leftLine, context)

        let rightText = "Page \(pageNumber)"
        let rightLine = CTLineCreateWithAttributedString(NSAttributedString(string: rightText, attributes: footerAttrs))
        let rightWidth = CTLineGetTypographicBounds(rightLine, nil, nil, nil)
        context.textPosition = CGPoint(x: pageWidth - horizontalMargin - CGFloat(rightWidth), y: bottomMargin - 28)
        CTLineDraw(rightLine, context)
    }

    // MARK: - Document Content Builder

    private static func buildAttributedDocument(for meeting: Meeting) -> NSAttributedString {
        let document = NSMutableAttributedString()

        let titleFont = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, 22, nil)
        let sectionFont = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, 11.5, nil)
        let bodyFont = CTFontCreateWithName("HelveticaNeue" as CFString, 11, nil)
        let bodyBoldFont = CTFontCreateWithName("HelveticaNeue-Medium" as CFString, 11, nil)
        let metaFont = CTFontCreateWithName("HelveticaNeue" as CFString, 10.5, nil)

        let titleStyle = makeParagraphStyle(lineSpacing: 4, paragraphSpacing: 8)
        let metaStyle = makeParagraphStyle(lineSpacing: 3, paragraphSpacing: 4)
        let sectionStyle = makeParagraphStyle(lineSpacing: 2, paragraphSpacing: 6, spaceBefore: 14)
        let bodyStyle = makeParagraphStyle(lineSpacing: 3.5, paragraphSpacing: 5)

        document.append(NSAttributedString(
            string: "\(meeting.title)\n",
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): titleFont,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): brandBlueColor,
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): titleStyle
            ]
        ))

        var metadataLines = [
            "Date: \(meeting.date.formatted(date: .complete, time: .shortened))",
            "Project: \(meeting.project.rawValue)"
        ]
        if meeting.recurrence != .none {
            metadataLines.append("Recurrence: \(meeting.recurrence.rawValue)")
        }

        document.append(NSAttributedString(
            string: metadataLines.joined(separator: "   |   ") + "\n",
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): metaFont,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): secondaryTextColor,
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): metaStyle
            ]
        ))

        appendBulletSection(
            title: "ATTENDEES",
            items: meeting.attendees,
            emptyText: "No attendees recorded.",
            sectionFont: sectionFont,
            bodyFont: bodyFont,
            sectionStyle: sectionStyle,
            bodyStyle: bodyStyle,
            to: document
        )

        appendBulletSection(
            title: "DISCUSSION POINTS",
            items: meeting.discussionPoints,
            emptyText: "No discussion points recorded.",
            sectionFont: sectionFont,
            bodyFont: bodyFont,
            sectionStyle: sectionStyle,
            bodyStyle: bodyStyle,
            to: document
        )

        appendBulletSection(
            title: "DECISIONS",
            items: meeting.decisions,
            emptyText: "No decisions recorded.",
            sectionFont: sectionFont,
            bodyFont: bodyFont,
            sectionStyle: sectionStyle,
            bodyStyle: bodyStyle,
            to: document
        )

        document.append(NSAttributedString(
            string: "ACTION ITEMS\n",
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): sectionFont,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): accentBlueColor,
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): sectionStyle
            ]
        ))

        if meeting.actionItems.isEmpty {
            document.append(NSAttributedString(
                string: "No action items recorded.\n",
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): bodyFont,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): secondaryTextColor,
                    NSAttributedString.Key(kCTParagraphStyleAttributeName as String): bodyStyle
                ]
            ))
        } else {
            for item in meeting.actionItems {
                let marker = item.status == .done ? "[x]" : "[ ]"
                document.append(NSAttributedString(
                    string: "\(marker) \(item.description)",
                    attributes: [
                        NSAttributedString.Key(kCTFontAttributeName as String): bodyBoldFont,
                        NSAttributedString.Key(kCTForegroundColorAttributeName as String): primaryTextColor,
                        NSAttributedString.Key(kCTParagraphStyleAttributeName as String): bodyStyle
                    ]
                ))

                var detailText = "   —   \(item.owner) (\(item.status.rawValue))"
                if let dueDate = item.dueDate {
                    detailText += "  •  Due \(dueDate.formatted(date: .abbreviated, time: .omitted))"
                }

                document.append(NSAttributedString(
                    string: detailText,
                    attributes: [
                        NSAttributedString.Key(kCTFontAttributeName as String): metaFont,
                        NSAttributedString.Key(kCTForegroundColorAttributeName as String): secondaryTextColor,
                        NSAttributedString.Key(kCTParagraphStyleAttributeName as String): bodyStyle
                    ]
                ))

                if item.isOverdue {
                    document.append(NSAttributedString(
                        string: "  [OVERDUE]",
                        attributes: [
                            NSAttributedString.Key(kCTFontAttributeName as String): sectionFont,
                            NSAttributedString.Key(kCTForegroundColorAttributeName as String): overdueRedColor,
                            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): bodyStyle
                        ]
                    ))
                }

                document.append(NSAttributedString(
                    string: "\n",
                    attributes: [
                        NSAttributedString.Key(kCTFontAttributeName as String): bodyFont,
                        NSAttributedString.Key(kCTParagraphStyleAttributeName as String): bodyStyle
                    ]
                ))
            }
        }

        return document
    }

    private static func appendBulletSection(
        title: String,
        items: [String],
        emptyText: String,
        sectionFont: CTFont,
        bodyFont: CTFont,
        sectionStyle: CTParagraphStyle,
        bodyStyle: CTParagraphStyle,
        to document: NSMutableAttributedString
    ) {
        document.append(NSAttributedString(
            string: "\(title)\n",
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): sectionFont,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): accentBlueColor,
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): sectionStyle
            ]
        ))

        if items.isEmpty {
            document.append(NSAttributedString(
                string: "\(emptyText)\n",
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): bodyFont,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): secondaryTextColor,
                    NSAttributedString.Key(kCTParagraphStyleAttributeName as String): bodyStyle
                ]
            ))
            return
        }

        let bullets = items.map { "•  \($0)" }.joined(separator: "\n") + "\n"
        document.append(NSAttributedString(
            string: bullets,
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): bodyFont,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): primaryTextColor,
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): bodyStyle
            ]
        ))
    }

    private static func makeParagraphStyle(
        lineSpacing: CGFloat,
        paragraphSpacing: CGFloat,
        spaceBefore: CGFloat = 0
    ) -> CTParagraphStyle {
        var line = lineSpacing
        var after = paragraphSpacing
        var before = spaceBefore

        return withUnsafePointer(to: &line) { linePtr in
            withUnsafePointer(to: &after) { afterPtr in
                withUnsafePointer(to: &before) { beforePtr in
                    let settings = [
                        CTParagraphStyleSetting(
                            spec: .lineSpacingAdjustment,
                            valueSize: MemoryLayout<CGFloat>.size,
                            value: linePtr
                        ),
                        CTParagraphStyleSetting(
                            spec: .paragraphSpacing,
                            valueSize: MemoryLayout<CGFloat>.size,
                            value: afterPtr
                        ),
                        CTParagraphStyleSetting(
                            spec: .paragraphSpacingBefore,
                            valueSize: MemoryLayout<CGFloat>.size,
                            value: beforePtr
                        )
                    ]
                    return CTParagraphStyleCreate(settings, settings.count)
                }
            }
        }
    }
}
