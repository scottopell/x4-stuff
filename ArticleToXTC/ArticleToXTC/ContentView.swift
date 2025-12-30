//
//  ContentView.swift
//  ArticleToXTC
//
//  Main UI for converting articles to XTC format
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

struct ContentView: View {
    @State private var markdownInput: String = sampleMarkdown
    @State private var x4Host: String = "192.168.0.176"
    @State private var filename: String = "article.xtc"

    @State private var isProcessing = false
    @State private var statusMessage: String = ""
    @State private var pageCount: Int = 0
    @State private var lastXTCData: Data?
    @State private var capturedPages: [CGImage] = []
    @State private var previewPageIndex: Int = 0
    @State private var showCapturedPreview = false

    @StateObject private var renderer = HTMLRenderer()

    var body: some View {
        HStack(spacing: 0) {
            // Left: Markdown Input
            VStack(alignment: .leading, spacing: 8) {
                Text("Markdown Input")
                    .font(.headline)

                TextEditor(text: $markdownInput)
                    .font(.system(.body, design: .monospaced))
                    .frame(minWidth: 350)
                    .border(Color.gray.opacity(0.3))
            }
            .padding()

            Divider()

            // Center: Preview (X4 dimensions)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("X4 Preview")
                        .font(.headline)

                    Spacer()

                    if !capturedPages.isEmpty {
                        Toggle("Captured", isOn: $showCapturedPreview)
                            .toggleStyle(.checkbox)
                            .font(.caption)
                    }

                    if showCapturedPreview && capturedPages.count > 0 {
                        HStack(spacing: 4) {
                            Button("◀") {
                                previewPageIndex = max(0, previewPageIndex - 1)
                            }
                            .disabled(previewPageIndex == 0)

                            Text("\(previewPageIndex + 1)/\(capturedPages.count)")
                                .font(.caption)
                                .frame(width: 50)

                            Button("▶") {
                                previewPageIndex = min(capturedPages.count - 1, previewPageIndex + 1)
                            }
                            .disabled(previewPageIndex >= capturedPages.count - 1)
                        }
                    } else if renderer.totalPages > 0 {
                        Text("Page \(renderer.currentPage)/\(renderer.totalPages)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                // Preview: either live WebView or captured page
                ZStack {
                    if showCapturedPreview && previewPageIndex < capturedPages.count {
                        // Show captured dithered page
                        Image(decorative: capturedPages[previewPageIndex], scale: 1.0)
                            .interpolation(.none)
                    } else {
                        // Live WebView
                        WebViewPreview(webView: renderer.webView)
                    }
                }
                .frame(width: X4Display.width, height: X4Display.height)
                .border(Color.black, width: 2)
                .background(Color.white)

                Text(showCapturedPreview ? "Showing dithered output" : renderer.statusText)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(height: 20)
            }
            .padding()

            Divider()

            // Right: Controls & Status
            VStack(alignment: .leading, spacing: 12) {
                Text("X4 Settings")
                    .font(.headline)

                HStack {
                    Text("Host:")
                        .frame(width: 60, alignment: .trailing)
                    TextField("IP Address", text: $x4Host)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 140)
                }

                HStack {
                    Text("Filename:")
                        .frame(width: 60, alignment: .trailing)
                    TextField("output.xtc", text: $filename)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 140)
                }

                Divider()

                // Actions
                VStack(spacing: 8) {
                    Button("Convert to XTC") {
                        Task { await convertToXTC() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isProcessing || markdownInput.isEmpty)
                    .frame(maxWidth: .infinity)

                    Button("Upload to X4") {
                        Task { await uploadToX4() }
                    }
                    .disabled(isProcessing || lastXTCData == nil)
                    .frame(maxWidth: .infinity)

                    Button("Convert & Upload") {
                        Task {
                            await convertToXTC()
                            if lastXTCData != nil {
                                await uploadToX4()
                            }
                        }
                    }
                    .disabled(isProcessing || markdownInput.isEmpty)
                    .frame(maxWidth: .infinity)

                    #if os(macOS)
                    Button("Save XTC File...") {
                        saveXTCFile()
                    }
                    .disabled(lastXTCData == nil)
                    .frame(maxWidth: .infinity)
                    #endif
                }

                Divider()

                // Status
                VStack(alignment: .leading, spacing: 6) {
                    Text("Status")
                        .font(.headline)

                    if isProcessing {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.7)
                            Text("Processing...")
                                .font(.caption)
                        }
                    }

                    Text(statusMessage)
                        .foregroundColor(statusMessage.contains("Error") ? .red : .secondary)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)

                    if pageCount > 0 {
                        Text("Pages: \(pageCount)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if let data = lastXTCData {
                        Text("XTC: \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()
            }
            .padding()
            .frame(width: 220)
        }
        .frame(minWidth: 1100, minHeight: 900)
    }

    // MARK: - Actions

    private func convertToXTC() async {
        isProcessing = true
        statusMessage = "Converting markdown to HTML..."

        do {
            // Step 1: Markdown -> HTML
            let html = MarkdownParser.toHTML(markdownInput)
            statusMessage = "Rendering HTML..."

            // Step 2: HTML -> Page images (via visible WebView)
            let pages = try await renderer.render(html: html)
            pageCount = pages.count
            statusMessage = "Rendered \(pages.count) pages. Dithering..."

            // Step 3: Dither images for e-ink
            var ditheredPages: [CGImage] = []
            for (i, page) in pages.enumerated() {
                statusMessage = "Dithering page \(i + 1)/\(pages.count)..."
                if let dithered = FloydSteinbergDither.dither(page) {
                    ditheredPages.append(dithered)
                }
            }

            // Store for preview
            capturedPages = ditheredPages
            previewPageIndex = 0
            showCapturedPreview = true

            statusMessage = "Packing XTC..."

            // Step 4: Pack into XTC
            let xtcData = XTCPacker.pack(pages: ditheredPages)
            lastXTCData = xtcData

            // Debug: save to temp file for inspection
            let debugPath = "/tmp/debug-article.xtc"
            try? xtcData.write(to: URL(fileURLWithPath: debugPath))
            print("DEBUG: Saved XTC to \(debugPath)")
            print("DEBUG: Pages: \(ditheredPages.count)")
            for (i, p) in ditheredPages.enumerated() {
                print("DEBUG: Page \(i): \(p.width)x\(p.height), bpp=\(p.bitsPerPixel)")
            }

            let size = ByteCountFormatter.string(fromByteCount: Int64(xtcData.count), countStyle: .file)
            statusMessage = "Ready! \(ditheredPages.count) pages, \(size)"

        } catch {
            statusMessage = "Error: \(error.localizedDescription)"
        }

        isProcessing = false
    }

    private func uploadToX4() async {
        guard let data = lastXTCData else { return }

        isProcessing = true
        statusMessage = "Uploading to X4 at \(x4Host)..."

        do {
            let success = try await X4Uploader.upload(data: data, filename: filename, host: x4Host)
            if success {
                statusMessage = "Uploaded \(filename) successfully!"
            }
        } catch {
            statusMessage = "Upload error: \(error.localizedDescription)"
        }

        isProcessing = false
    }

    #if os(macOS)
    private func saveXTCFile() {
        guard let data = lastXTCData else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.data]
        panel.nameFieldStringValue = filename

        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url)
                statusMessage = "Saved to \(url.lastPathComponent)"
            } catch {
                statusMessage = "Save error: \(error.localizedDescription)"
            }
        }
    }
    #endif
}

// MARK: - Sample Content

private let sampleMarkdown = """
# EPUB Upload Test

This is a test article to verify **XTC rendering** on the XTEINK X4 e-reader.

If you can read this with proper formatting, our Swift-based XTC generator works!

## Second Section

This section tests whether the device parses chapter structure from XTC content.

**Bold text** and *italic text* should render correctly now.

> This is a blockquote. It should have a nice left border and italic styling.

Here's some `inline code` for testing.

```
// Code block example
func hello() {
    print("Hello, X4!")
}
```

Testing complete. Generated with ArticleToXTC on macOS/iOS.
"""

#Preview {
    ContentView()
}
