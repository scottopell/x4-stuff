//
//  ConvertArticleIntent.swift
//  ArticleToXTC
//
//  App Intent for Shortcuts integration - converts HTML article to XTC and uploads to X4
//

import AppIntents
import Foundation
import CoreGraphics

@available(iOS 16.0, macOS 13.0, *)
struct ConvertArticleIntent: AppIntent {
    static var title: LocalizedStringResource = "Convert Article to X4"
    static var description = IntentDescription("Converts an HTML article to XTC format and uploads it to your X4 e-reader")

    @Parameter(title: "Article HTML", description: "The HTML content of the article")
    var articleHTML: String

    @Parameter(title: "Title", description: "Article title (used as filename)")
    var articleTitle: String?

    @Parameter(title: "X4 IP Address", description: "IP address of your X4 device (uses saved default if empty)")
    var x4Host: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Convert \(\.$articleTitle) to X4") {
            \.$articleHTML
            \.$x4Host
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let device = X4Device()

        // Use provided host or fall back to saved default
        if let host = x4Host, !host.isEmpty {
            device.host = host
        }

        // Generate filename from title
        let filename: String
        if let title = articleTitle, !title.isEmpty {
            // Sanitize title for filename
            let sanitized = title
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
                .prefix(50)
            filename = "\(sanitized).xtc"
        } else {
            filename = "article-\(Date().timeIntervalSince1970).xtc"
        }

        // Wrap HTML if it's not already a full document
        let fullHTML: String
        if articleHTML.lowercased().contains("<html") {
            fullHTML = articleHTML
        } else {
            fullHTML = """
            <!DOCTYPE html>
            <html>
            <head><meta charset="utf-8"></head>
            <body>\(articleHTML)</body>
            </html>
            """
        }

        // Render HTML to pages
        let renderer = HTMLRenderer()
        let pages: [CGImage]
        do {
            pages = try await renderer.render(html: fullHTML)
        } catch {
            throw ConvertArticleError.renderFailed(error.localizedDescription)
        }

        guard !pages.isEmpty else {
            throw ConvertArticleError.noPages
        }

        // Dither pages for e-ink
        var ditheredPages: [CGImage] = []
        for page in pages {
            if let dithered = FloydSteinbergDither.dither(page) {
                ditheredPages.append(dithered)
            }
        }

        guard !ditheredPages.isEmpty else {
            throw ConvertArticleError.ditherFailed
        }

        // Pack into XTC format
        let xtcData = XTCPacker.pack(pages: ditheredPages)

        // Check connection
        let connected = await device.checkConnection()
        if !connected {
            throw ConvertArticleError.connectionFailed(device.connectionError ?? "Cannot connect to X4")
        }

        // Upload
        do {
            try await device.upload(data: xtcData, filename: filename)
        } catch {
            throw ConvertArticleError.uploadFailed(error.localizedDescription)
        }

        return .result(value: "Uploaded \(filename) (\(ditheredPages.count) pages) to X4")
    }
}

@available(iOS 16.0, macOS 13.0, *)
enum ConvertArticleError: Swift.Error, CustomLocalizedStringResourceConvertible {
    case renderFailed(String)
    case noPages
    case ditherFailed
    case connectionFailed(String)
    case uploadFailed(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .renderFailed(let msg):
            return "Failed to render article: \(msg)"
        case .noPages:
            return "Article rendered to zero pages"
        case .ditherFailed:
            return "Failed to process images for e-ink"
        case .connectionFailed(let msg):
            return "Cannot connect to X4: \(msg)"
        case .uploadFailed(let msg):
            return "Upload failed: \(msg)"
        }
    }
}

// MARK: - App Shortcuts Provider

@available(iOS 16.0, macOS 13.0, *)
struct ArticleToXTCShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ConvertArticleIntent(),
            phrases: [
                "Send article to \(.applicationName)",
                "Convert article with \(.applicationName)",
                "Upload to X4 with \(.applicationName)"
            ],
            shortTitle: "Convert Article",
            systemImageName: "doc.richtext"
        )
    }
}
