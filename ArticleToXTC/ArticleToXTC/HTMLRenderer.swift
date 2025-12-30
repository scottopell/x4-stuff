//
//  HTMLRenderer.swift
//  ArticleToXTC
//
//  Renders HTML to paginated images using WebKit
//

import Foundation
import WebKit
import SwiftUI

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// X4 display dimensions
enum X4Display {
    static let width: CGFloat = 480
    static let height: CGFloat = 800
    static let margin: CGFloat = 20
}

/// Observable renderer that exposes WebView for preview
@MainActor
class HTMLRenderer: NSObject, ObservableObject, WKNavigationDelegate {
    @Published var isLoading = false
    @Published var currentPage = 0
    @Published var totalPages = 0
    @Published var statusText = ""

    let webView: WKWebView

    private var continuation: CheckedContinuation<[CGImage], Error>?
    private var htmlContent: String = ""

    override init() {
        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = true

        let frame = CGRect(x: 0, y: 0, width: X4Display.width, height: X4Display.height)
        webView = WKWebView(frame: frame, configuration: config)

        super.init()
        webView.navigationDelegate = self
    }

    /// Render HTML to paginated CGImages
    func render(html: String) async throws -> [CGImage] {
        isLoading = true
        statusText = "Loading HTML..."

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            self.htmlContent = html

            let styledHTML = wrapWithPaginationStyle(html)
            webView.loadHTMLString(styledHTML, baseURL: nil)
        }
    }

    /// Wrap HTML with CSS for proper e-ink rendering
    private func wrapWithPaginationStyle(_ html: String) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=\(Int(X4Display.width)), initial-scale=1.0">
            <style>
                * {
                    box-sizing: border-box;
                    -webkit-font-smoothing: none;
                }
                html, body {
                    margin: 0;
                    padding: 0;
                    font-family: Georgia, 'Times New Roman', serif;
                    font-size: 32px;
                    line-height: 1.4;
                    color: black;
                    background: white;
                }
                body {
                    padding: \(Int(X4Display.margin))px;
                }
                h1 {
                    font-size: 48px;
                    font-weight: bold;
                    margin: 0 0 24px 0;
                    line-height: 1.2;
                }
                h2 {
                    font-size: 40px;
                    font-weight: bold;
                    margin: 32px 0 16px 0;
                    line-height: 1.3;
                }
                h3 {
                    font-size: 36px;
                    font-weight: bold;
                    margin: 24px 0 12px 0;
                }
                p {
                    margin: 0 0 20px 0;
                    text-align: justify;
                    hyphens: auto;
                    -webkit-hyphens: auto;
                }
                strong, b {
                    font-weight: bold;
                }
                em, i {
                    font-style: italic;
                }
                img {
                    max-width: 100%;
                    height: auto;
                }
                blockquote {
                    margin: 20px 0;
                    padding-left: 24px;
                    border-left: 4px solid #333;
                    font-style: italic;
                }
                code {
                    font-family: Menlo, Monaco, monospace;
                    font-size: 28px;
                    background: #ddd;
                    padding: 4px 8px;
                }
                pre {
                    font-family: Menlo, Monaco, monospace;
                    font-size: 24px;
                    background: #ddd;
                    padding: 20px;
                    overflow-x: auto;
                    white-space: pre-wrap;
                }
            </style>
        </head>
        <body>
        \(html)
        </body>
        </html>
        """
    }

    // MARK: - WKNavigationDelegate

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            await capturePages()
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            isLoading = false
            statusText = "Load failed: \(error.localizedDescription)"
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }

    private func capturePages() async {
        do {
            statusText = "Measuring content..."

            // Get total content height
            let contentHeight = try await webView.evaluateJavaScript("document.body.scrollHeight") as? CGFloat ?? X4Display.height

            let pageHeight = X4Display.height
            totalPages = Int(ceil(contentHeight / pageHeight))
            var pages: [CGImage] = []

            for pageIndex in 0..<totalPages {
                currentPage = pageIndex + 1
                statusText = "Capturing page \(currentPage)/\(totalPages)..."

                let yOffset = CGFloat(pageIndex) * pageHeight

                // Scroll to page position
                try await webView.evaluateJavaScript("window.scrollTo(0, \(yOffset))")

                // Delay for rendering
                try await Task.sleep(nanoseconds: 100_000_000)  // 100ms

                // Capture snapshot at 1x scale (not Retina 2x)
                let config = WKSnapshotConfiguration()
                config.rect = CGRect(x: 0, y: 0, width: X4Display.width, height: pageHeight)
                config.snapshotWidth = NSNumber(value: Int(X4Display.width))  // Force 1x scale

                let image = try await webView.takeSnapshot(configuration: config)

                #if canImport(AppKit)
                if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    // Scale down to exact X4 dimensions (Retina captures at 2x)
                    if let scaled = scaleToX4(cgImage) {
                        pages.append(scaled)
                    }
                }
                #else
                if let cgImage = image.cgImage {
                    if let scaled = scaleToX4(cgImage) {
                        pages.append(scaled)
                    }
                }
                #endif
            }

            isLoading = false
            statusText = "Captured \(pages.count) pages"
            continuation?.resume(returning: pages)
            continuation = nil

        } catch {
            isLoading = false
            statusText = "Capture failed: \(error.localizedDescription)"
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }

    /// Scale image to exact X4 dimensions
    private func scaleToX4(_ image: CGImage) -> CGImage? {
        let targetWidth = Int(X4Display.width)
        let targetHeight = Int(X4Display.height)

        // If already correct size, return as-is
        if image.width == targetWidth && image.height == targetHeight {
            return image
        }

        // Create context at target size
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Draw scaled
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))

        return context.makeImage()
    }
}

// MARK: - SwiftUI WebView Wrapper

#if canImport(AppKit)
struct WebViewPreview: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView {
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
#else
struct WebViewPreview: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
#endif
