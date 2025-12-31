//
//  ContentViewiOS.swift
//  ArticleToXTC
//
//  Simple iOS UI for converting articles to XTC format
//

#if os(iOS)
import SwiftUI

struct ContentViewiOS: View {
    @ObservedObject var device: X4Device

    @State private var markdownInput: String = sampleMarkdown
    @State private var filename: String = "article.xtc"

    @State private var isProcessing = false
    @State private var statusMessage: String = ""
    @State private var pageCount: Int = 0
    @State private var lastXTCData: Data?

    @StateObject private var renderer = HTMLRenderer()

    var body: some View {
        NavigationStack {
            Form {
                Section("X4 Device") {
                    HStack {
                        TextField("IP Address", text: $device.host)
                            .keyboardType(.decimalPad)
                        Circle()
                            .fill(device.isConnected ? Color.green : Color.gray)
                            .frame(width: 10, height: 10)
                    }
                    TextField("Filename", text: $filename)
                }

                Section("Article Content") {
                    TextEditor(text: $markdownInput)
                        .frame(minHeight: 200)
                        .font(.system(.body, design: .monospaced))
                }

                Section {
                    Button(action: { Task { await convertAndUpload() } }) {
                        HStack {
                            if isProcessing {
                                ProgressView()
                                    .padding(.trailing, 8)
                            }
                            Text(isProcessing ? "Processing..." : "Convert & Upload")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .disabled(isProcessing || markdownInput.isEmpty)
                }

                if !statusMessage.isEmpty {
                    Section("Status") {
                        Text(statusMessage)
                            .foregroundColor(statusMessage.contains("Error") ? .red : .primary)

                        if pageCount > 0 {
                            Text("Pages: \(pageCount)")
                                .foregroundColor(.secondary)
                        }

                        if let data = lastXTCData {
                            Text("Size: \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))")
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("ArticleToXTC")
        }
    }

    // MARK: - Actions

    private func convertAndUpload() async {
        isProcessing = true
        statusMessage = "Converting markdown..."

        do {
            // Step 1: Markdown -> HTML
            let html = MarkdownParser.toHTML(markdownInput)
            statusMessage = "Rendering..."

            // Step 2: HTML -> Page images
            let pages = try await renderer.render(html: html)
            pageCount = pages.count
            statusMessage = "Dithering \(pages.count) pages..."

            // Step 3: Dither for e-ink
            var ditheredPages: [CGImage] = []
            for page in pages {
                if let dithered = FloydSteinbergDither.dither(page) {
                    ditheredPages.append(dithered)
                }
            }

            // Step 4: Pack into XTC
            statusMessage = "Packing XTC..."
            let xtcData = XTCPacker.pack(pages: ditheredPages)
            lastXTCData = xtcData

            // Step 5: Upload
            statusMessage = "Connecting to \(device.host)..."
            let connected = await device.checkConnection()
            if !connected {
                statusMessage = device.connectionError ?? "Cannot connect to X4"
                isProcessing = false
                return
            }

            statusMessage = "Uploading..."
            try await device.upload(data: xtcData, filename: filename)
            statusMessage = "Uploaded \(filename) successfully!"

        } catch {
            statusMessage = "Error: \(error.localizedDescription)"
        }

        isProcessing = false
    }
}

#Preview {
    ContentViewiOS(device: X4Device())
}
#endif
