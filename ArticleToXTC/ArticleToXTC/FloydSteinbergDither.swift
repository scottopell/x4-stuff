//
//  FloydSteinbergDither.swift
//  ArticleToXTC
//
//  Floyd-Steinberg dithering for e-ink display optimization
//

import Foundation
import CoreGraphics

#if canImport(AppKit)
import AppKit
typealias PlatformImage = NSImage
#else
import UIKit
typealias PlatformImage = UIImage
#endif

struct FloydSteinbergDither {

    /// Apply Floyd-Steinberg dithering to convert grayscale to 1-bit
    /// Returns a CGImage with 1-bit per pixel
    static func dither(_ image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height

        // Convert to grayscale first if needed
        guard let grayscaleImage = toGrayscale(image) else { return nil }

        // Get pixel data as floats for error diffusion
        guard let dataProvider = grayscaleImage.dataProvider,
              let pixelData = dataProvider.data,
              let bytes = CFDataGetBytePtr(pixelData) else {
            return nil
        }

        let bytesPerRow = grayscaleImage.bytesPerRow

        // Create float buffer for error diffusion
        var buffer = [Float](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                buffer[y * width + x] = Float(bytes[y * bytesPerRow + x])
            }
        }

        // Floyd-Steinberg error diffusion
        // Error distribution pattern:
        //        X   7/16
        //  3/16 5/16 1/16

        for y in 0..<height {
            for x in 0..<width {
                let idx = y * width + x
                let oldPixel = buffer[idx]
                let newPixel: Float = oldPixel > 127.5 ? 255.0 : 0.0
                buffer[idx] = newPixel

                let error = oldPixel - newPixel

                // Distribute error to neighbors
                if x + 1 < width {
                    buffer[idx + 1] += error * 7.0 / 16.0
                }
                if y + 1 < height {
                    if x > 0 {
                        buffer[(y + 1) * width + (x - 1)] += error * 3.0 / 16.0
                    }
                    buffer[(y + 1) * width + x] += error * 5.0 / 16.0
                    if x + 1 < width {
                        buffer[(y + 1) * width + (x + 1)] += error * 1.0 / 16.0
                    }
                }
            }
        }

        // Create 1-bit output image
        return createBinaryImage(from: buffer, width: width, height: height)
    }

    /// Convert any CGImage to grayscale
    private static func toGrayscale(_ image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height

        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// Create grayscale CGImage from float buffer (for XTC packing)
    private static func createBinaryImage(from buffer: [Float], width: Int, height: Int) -> CGImage? {
        // Create 8-bit grayscale image (easier for XTC packer to handle)
        var pixels = [UInt8](repeating: 0, count: width * height)
        for i in 0..<buffer.count {
            pixels[i] = buffer[i] > 127.5 ? 255 : 0
        }

        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        return context.makeImage()
    }
}

// MARK: - Platform Image Extensions

extension PlatformImage {
    var cgImageValue: CGImage? {
        #if canImport(AppKit)
        return cgImage(forProposedRect: nil, context: nil, hints: nil)
        #else
        return cgImage
        #endif
    }
}
