//
//  XTCPacker.swift
//  ArticleToXTC
//
//  Packs rendered pages into XTC binary format for XTEINK X4
//

import Foundation
import CoreGraphics

/// XTC file format:
/// - Header (56 bytes): magic, version, page count, offsets
/// - Index (16 bytes per page): offset, size, width, height
/// - Page blobs: XTG header (20 bytes) + 1-bit packed bitmap
struct XTCPacker {

    /// Pack rendered 1-bit images into XTC format
    static func pack(pages: [CGImage]) -> Data {
        let totalPages = pages.count

        // Calculate offsets
        // Header: 56 bytes, Index: 16 bytes per page
        let dataOffsetStart = 56 + (16 * totalPages)
        var currentOffset = dataOffsetStart

        var indexEntries = Data()
        var pageBlobs = Data()

        for image in pages {
            let width = image.width
            let height = image.height

            // Get 1-bit packed bitmap data
            let bitmapData = extractPackedBitmap(from: image)

            // XTG header (20 bytes)
            var xtgHeader = Data()
            xtgHeader.append(littleEndian: UInt32(0x00475458))  // Magic 'XTG\0'
            xtgHeader.append(littleEndian: UInt16(width))
            xtgHeader.append(littleEndian: UInt16(height))
            xtgHeader.append(UInt8(0))  // Reserved
            xtgHeader.append(UInt8(0))  // Reserved
            let stride = ((width + 7) / 8) * height
            xtgHeader.append(littleEndian: UInt32(stride))
            xtgHeader.append(littleEndian: UInt64(0))  // Reserved

            let blob = xtgHeader + bitmapData
            let blobSize = blob.count

            // Index entry (16 bytes)
            var indexEntry = Data()
            indexEntry.append(littleEndian: UInt64(currentOffset))
            indexEntry.append(littleEndian: UInt32(blobSize))
            indexEntry.append(littleEndian: UInt16(width))
            indexEntry.append(littleEndian: UInt16(height))

            indexEntries.append(indexEntry)
            pageBlobs.append(blob)

            currentOffset += blobSize
        }

        // File header (56 bytes)
        // Format: <IHHBBBBIQQQQQ (matches Python EPUB2XTC)
        // The Python code passes: magic, ver, pages, 0,0,0,0, 0, 0, 56, data_off, 0, 0
        // Which maps to: I, H, H, B,B,B,B, I, Q(=0), Q(=56), Q(=data), Q(=0), Q(=0)
        var header = Data()
        header.append(littleEndian: UInt32(0x00435458))  // Offset 0: Magic 'XTC\0' (4 bytes)
        header.append(littleEndian: UInt16(0x0100))      // Offset 4: Version 1.0 (2 bytes)
        header.append(littleEndian: UInt16(totalPages))  // Offset 6: Page count (2 bytes)
        header.append(contentsOf: [UInt8](repeating: 0, count: 4))  // Offset 8: Reserved BBBB (4 bytes)
        header.append(littleEndian: UInt32(0))           // Offset 12: Reserved I (4 bytes)
        header.append(littleEndian: UInt64(0))           // Offset 16: Reserved Q (8 bytes)
        header.append(littleEndian: UInt64(56))          // Offset 24: Index offset Q (8 bytes)
        header.append(littleEndian: UInt64(dataOffsetStart))  // Offset 32: Data offset Q (8 bytes)
        header.append(littleEndian: UInt64(0))           // Offset 40: Reserved Q (8 bytes)
        header.append(littleEndian: UInt64(0))           // Offset 48: Reserved Q (8 bytes)
        // Total: 4+2+2+4+4+8+8+8+8+8 = 56 bytes

        return header + indexEntries + pageBlobs
    }

    /// Extract 1-bit packed bitmap from CGImage
    /// Expects grayscale or 1-bit input
    private static func extractPackedBitmap(from image: CGImage) -> Data {
        let width = image.width
        let height = image.height
        let bytesPerRow = (width + 7) / 8

        // Get pixel data
        guard let dataProvider = image.dataProvider,
              let pixelData = dataProvider.data,
              let bytes = CFDataGetBytePtr(pixelData) else {
            return Data(count: bytesPerRow * height)
        }

        let bitsPerPixel = image.bitsPerPixel
        let srcBytesPerRow = image.bytesPerRow

        var packedData = Data(count: bytesPerRow * height)

        packedData.withUnsafeMutableBytes { destPtr in
            guard let dest = destPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }

            for y in 0..<height {
                for x in 0..<width {
                    let byteIndex = x / 8
                    let bitIndex = 7 - (x % 8)  // MSB first

                    // Get source pixel value
                    let srcOffset = y * srcBytesPerRow + x * (bitsPerPixel / 8)
                    let pixelValue = bytes[srcOffset]

                    // White = 1, Black = 0 (or threshold at 128)
                    let bit: UInt8 = pixelValue > 128 ? 1 : 0

                    let destOffset = y * bytesPerRow + byteIndex
                    dest[destOffset] |= (bit << bitIndex)
                }
            }
        }

        return packedData
    }
}

// MARK: - Data Helpers

extension Data {
    mutating func append(littleEndian value: UInt16) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }

    mutating func append(littleEndian value: UInt32) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }

    mutating func append(littleEndian value: UInt64) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }
}
