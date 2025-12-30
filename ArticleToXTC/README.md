# ArticleToXTC

Native Swift/SwiftUI app for converting articles to XTC format for the XTEINK X4 e-ink reader.

## Why XTC?

The X4 supports multiple formats (TXT, EPUB, XTC), but XTC provides the best reading experience:

| Format | Rendering | Bold/Italic | Headers | Quality |
|--------|-----------|-------------|---------|---------|
| TXT | On-device | No | No | Basic |
| EPUB | On-device | No | No | Basic |
| XTC | Pre-rendered bitmaps | Yes | Yes | Excellent |

XTC files contain pre-rendered, dithered page images optimized for e-ink. This gives you full control over typography, layout, and formatting.

## Current Status: macOS App

The macOS app provides a complete workflow for converting Markdown articles to XTC:

### Features

- **Live Preview**: See exactly how your article will render at X4's 480×800 resolution
- **Page Navigation**: Browse through captured pages before uploading
- **Floyd-Steinberg Dithering**: Optimized for e-ink display characteristics
- **Direct Upload**: Send XTC files to X4 over WiFi (same network mode)
- **Save to File**: Export XTC for manual transfer

### Workflow

1. Put your X4 in "Upload from PC" mode (Sync → Upload from PC)
2. Note the IP address shown on the device
3. Open ArticleToXTC on your Mac
4. Paste or type your Markdown content
5. Enter the X4's IP address
6. Click "Convert & Upload"

### Building

1. Open `ArticleToXTC.xcodeproj` in Xcode
2. Select your development team for signing
3. Build and run (Cmd+R)

**Note**: App Sandbox must be disabled for WKWebView rendering to work properly.

## Planned: iOS App with Shortcuts Integration

The goal is to enable this workflow from iPhone:

```
Safari Reading List → iOS Shortcut → ArticleToXTC → X4
```

### Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    iOS Shortcuts                         │
│  ┌─────────────┐    ┌──────────────┐    ┌────────────┐  │
│  │ Get Reading │ →  │ Get Article  │ →  │ Run Intent │  │
│  │ List Items  │    │ from Safari  │    │            │  │
│  └─────────────┘    └──────────────┘    └────────────┘  │
└─────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────┐
│              ArticleToXTC App Intent                     │
│                                                          │
│  Input: Article title, body (HTML), metadata            │
│                                                          │
│  Processing:                                             │
│    1. Render HTML via WKWebView                         │
│    2. Capture page snapshots                            │
│    3. Apply Floyd-Steinberg dithering                   │
│    4. Pack into XTC binary format                       │
│    5. Upload to X4 via HTTP POST                        │
│                                                          │
│  Output: Success/failure status                         │
└─────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────┐
│                      XTEINK X4                           │
│                                                          │
│  POST /edit (multipart/form-data)                       │
│    → File appears on SD card                            │
│    → Ready to read with full formatting                 │
└─────────────────────────────────────────────────────────┘
```

### iOS Implementation Plan

1. **App Intents Extension**: Define custom intent to receive article data from Shortcuts
2. **Shared Rendering Code**: Same WebKit → dither → XTC pipeline as macOS
3. **Background Processing**: Handle conversion in intent handler
4. **Network Discovery**: Optionally discover X4 on local network or use saved IP

### Shortcuts Integration

The iOS app will expose an App Intent callable from Shortcuts:

**Intent**: "Convert Article to X4"

**Parameters**:
- `title` (String): Article title
- `body` (String): Article body as HTML
- `author` (String, optional): Author name
- `x4Host` (String): X4 IP address

**Returns**:
- `success` (Bool): Whether upload succeeded
- `message` (String): Status message

### Example Shortcut

```
1. Get items from Reading List
2. For each item:
   a. Get Article from Web Page (Safari Reader)
   b. Run "Convert Article to X4" intent
      - title: Article Title
      - body: Article Body
      - x4Host: "192.168.0.176"
3. Show notification: "Synced X articles to X4"
```

## XTC Format Reference

The XTC format was reverse-engineered from the [EPUB2XTC](https://github.com/Rafal-P-Mazur/EPUB2XTC) project.

### File Structure

```
┌──────────────────────────────────────┐
│ Header (56 bytes)                    │
│   Magic: 'XTC\0' (0x00435458)        │
│   Version: 0x0100                    │
│   Page count                         │
│   Index offset (56)                  │
│   Data offset                        │
├──────────────────────────────────────┤
│ Index (16 bytes × page count)        │
│   Per page: offset, size, w, h       │
├──────────────────────────────────────┤
│ Page Blobs                           │
│   XTG header (22 bytes) + 1-bit data │
└──────────────────────────────────────┘
```

### Page Dimensions

- Width: 480 pixels
- Height: 800 pixels
- Format: 1-bit packed bitmap (black/white)
- Dithering: Floyd-Steinberg recommended

## Dependencies

- Swift 5.5+
- macOS 12+ / iOS 15+
- WebKit (WKWebView for HTML rendering)
- No external dependencies

## License

MIT
