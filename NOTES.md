# XTEINK X4 Research Notes

Device: XTEINK X4
Firmware: XTOS V3.1.4 (updated 2025-12-27)
Hardware: ESP32-C3 microcontroller
Device ID: 12967008
STA-MAC: 08:92:72:C5:DC:60
AP-MAC: 08:92:72:C5:DC:61
Storage: 14.89 GB SD card (bundled)

---

## Sync Mechanisms Overview

| Mode | Access | Use Case |
|------|--------|----------|
| Same-Network ("Upload from PC") | Device joins WiFi, exposes web UI | PC/Mac file management |
| Hotspot Mode | Device creates AP, phone connects | Mobile without shared WiFi (not yet explored) |
| Cloud Sync | `gotaserver.xteink.com` | Firmware updates |
| USB/SD Card | Physical access | Direct file transfer |

### Cloud API (from community research):
```
GET http://gotaserver.xteink.com/api/check-update?current_version=V3.0.1&device_type=ESP32C3&device_id=1111
GET http://gotaserver.xteink.com/api/download/ESP32C3/V3.0.[version]/V3.0.[version]-EN.bin
```

---

## Same-Network Mode ("Upload from PC")

**Status**: Fully explored and working

### Access Steps:
1. On X4: `Sync → Upload from PC`
2. Device joins configured WiFi network
3. Device displays its IP address on screen
4. Access web interface from browser at that IP

### Network Details (First-Hand - 2025-12-28):
- Device IP: `192.168.0.176` (assigned by router DHCP)
- Web interface: `http://192.168.0.176/`
- Interface languages: English, 中文简体, 日本語

### Discovered Endpoints:
| Endpoint | Method | Purpose | Notes |
|----------|--------|---------|-------|
| `/` | GET | Main WiFi config page | Language selector, WiFi setup |
| `/edit` | GET | File manager UI | Full file browser with upload |
| `/edit` | POST | **Upload file** | `multipart/form-data`, field `data`, filename=path |
| `/edit` | PUT | Create file/folder | FormData with `path` field |
| `/list?dir=/` | GET | List directory | Returns JSON array |
| `/status` | GET | Device status | SD card info, storage |
| `/webRead_language` | GET | Get language setting | |
| `/Read_staNameIp` | GET | Get network info | Returns IP, signal strength |

### Upload API:
```javascript
POST /edit
Content-Type: multipart/form-data

FormData:
  - field: "data"
  - filename: "/path/to/file.txt"  (destination path on device)
  - content: [file bytes]
```

### FSBrowser Origin (Key Finding):
The `/edit` endpoint is **not custom to XTEINK** - it's the standard ESP32 FSBrowser pattern used across thousands of ESP32 projects. This means:

- Well-documented, battle-tested code
- Multipart/form-data is the **only** supported format (no JSON)
- Filename in multipart header determines destination path

Reference implementation: [WebServer-esp32 FSBrowser.ino](https://github.com/zhouhan0126/WebServer-esp32/blob/master/examples/FSBrowser/FSBrowser.ino)

### FSBrowser Full API:

| Endpoint | Method | Purpose |
|----------|--------|---------|
| `/edit` | GET | Load editor UI (edit.htm) |
| `/edit` | POST | Upload file (multipart/form-data) |
| `/edit` | PUT | Create file/dir (trailing `/` = directory) |
| `/edit` | DELETE | Delete file/dir (trailing `/` required for dirs) |
| `/list?dir=/` | GET | List directory contents (JSON) |
| `/all` | GET | Heap status, analog input, GPIO as JSON |
| `/*` | GET | Serve file from filesystem |

**Important**: Directory operations require trailing slash in path:
- Create dir: `PUT /edit` with `path=/mydir/`
- Delete dir: `DELETE /edit` with `path=/mydir/`
- Files: no trailing slash needed

### Curl Examples (from FSBrowser.ino):
```bash
# Upload single file
curl -X POST -F "data=@index.htm" http://192.168.0.176/edit

# Upload gzipped file (served transparently)
curl -X POST -F "data=@edit.htm.gz" http://192.168.0.176/edit

# Bulk upload all files in directory
for file in `ls -A1`; do curl -F "file=@$PWD/$file" http://192.168.0.176/edit; done
```

Note: Both `data=@file` and `file=@file` field names work - the handler extracts filename from the multipart header regardless of field name.

### Performance Characteristics (2025-12-28):
| Operation | Time | Notes |
|-----------|------|-------|
| TCP connect | ~300ms | Device may sleep, first connect slower |
| Send 621 bytes | 18ms | ~34 KB/s |
| Response (write to SD) | ~1200ms | Likely SD card write time |
| Total upload (small file) | ~1.5s | |

### Web UI Settings:
- SD card toggle (enabled/disabled)
- SD Card Frequency: 50MHz
- Long Press Trigger Time: 300ms

### File System Notes:
- **TXT books**: Auto-generates `.i` (index) and `.z` (chapter) companion files
- **EPUB cache**: Stored in `XTCache/EPUB/`
- **WiFi config**: `/system/wifi.config`

---

## Hotspot Mode

**Status**: Not yet explored

### Access:
- Menu path: `Sync → More Transfer Options` (?)
- Expected IP: `192.168.4.1` (ESP32 default AP mode)

### Open Questions:
- Does it expose the same `/edit` endpoint?
- What's the SSID format?
- Preferred method for iOS Shortcut? (no shared WiFi needed)

---

## TXT Companion Files (.i / .z)

Device auto-generates index files for TXT books. Reverse-engineered 2025-12-28.

### .z1 file (chapter marker)
- Single byte: `0x0a` (newline)
- Placeholder for single-chapter books
- Multi-chapter: `.z1`, `.z2`, etc.

### .i1 file (page index)
ASCII-encoded 8-digit decimal numbers, concatenated:

```
[8 bytes] "00000001" (header/version)
[8 bytes] Page 1 end byte offset
[8 bytes] Page 2 end byte offset (if >2 pages)
...
[8 bytes] Total file size (last entry)
```

**Example - 460 byte file, 2 pages:**
```
00000001  - header
00000208  - page 1 ends at byte 208
00000460  - file size
```

**Key Finding**: Raw .txt uploads work - device generates .i/.z automatically.

---

## Text Encoding Support (Tested 2025-12-28)

| Encoding | BOM | Renders Correctly | Notes |
|----------|-----|-------------------|-------|
| UTF-8 | No | ✅ Yes | **Recommended** |
| UTF-8 | Yes (`ef bb bf`) | ✅ Yes | BOM ignored, works fine |
| UTF-16LE | No | ✅ Yes | Works despite 2-byte chars |
| UTF-16LE | Yes (`ff fe`) | ❌ No | **iOS Shortcuts default** - first char after BOM eaten |
| UTF-16BE | Yes (`fe ff`) | ❌ No | Glitchy rendering |

### Key Finding:
The issue is **UTF-16 + BOM** combination. The device mishandles the BOM, causing the first character(s) to be dropped or corrupted.

**iOS Shortcuts Problem**: Shortcuts produces UTF-16LE with BOM (`ff fe` prefix), which is the exact problematic encoding.

### Solutions for iOS Shortcuts:
1. **Scriptable app** (free) - JavaScript can read UTF-16, output UTF-8
2. **Pythonista** ($10) - Python encoding conversion
3. **a]shell** - run `iconv -f UTF-16LE -t UTF-8`
4. Strip the BOM before upload (if possible)

---

## XTC File Format

Binary format for EPUB conversions. Not publicly documented.

*Not yet investigated.*

---

## iOS Shortcut Integration

### Status:
- [x] Article extraction to plain/rich text (user's existing shortcut)
- [x] HTTP POST mechanism ready
- [x] Upload endpoint identified: `POST /edit`
- [x] Confirmed: raw .txt works, device generates companion files
- [ ] Test end-to-end from iOS (same-network mode)
- [ ] Explore hotspot mode (may be better - no shared WiFi)

### Workflow (same-network mode):
```
Safari Reading List Item
    ↓ (iOS Shortcut)
Extract article text
    ↓
POST /edit (multipart/form-data)
  - field: "data"
  - filename: "/ArticleName.txt"
    ↓
Article appears on device SD card
    ↓
Device auto-generates .i1/.z1 companion files
```

---

## Tools Created

| File | Purpose |
|------|---------|
| `upload.py` | CLI upload with detailed timing/progress |
| `tui.py` | Interactive file browser (rich + curses) |

---

## Open Questions

1. **Hotspot mode**: Does it work the same as same-network mode?
2. **Cloud API**: Any undocumented endpoints for content sync?
3. **XTC format**: Worth reverse-engineering for richer content?

---

## Session Log

### 2025-12-29
- Cleaned up debug code from ContentView.swift (removed /tmp writes and print statements)
- Enhanced X4Uploader → X4Device class with:
  - Connection status tracking (`isConnected`, `connectionError`)
  - Specific error messages for timeout, unreachable host, network issues
  - Host persistence via UserDefaults
- Full FSBrowser implementation:
  - `listDirectory()` - list files/folders with JSON parsing
  - `upload()` - multipart form-data upload to any path
  - `deleteFile()` - DELETE request support
  - `createFile()` - PUT request for new files/folders
  - `downloadFile()` - GET file contents
- New X4FileBrowser.swift view:
  - Connection bar with status indicator
  - Directory navigation with breadcrumbs
  - File list with icons based on extension
  - Upload/download/delete via toolbar and context menu
  - Confirmation dialog for destructive operations
- App now uses TabView with two tabs: Converter and Files
- Shared X4Device instance across tabs for consistent state

### 2025-12-28
- Explored same-network mode web interface via Playwright
- Discovered upload API (`POST /edit`)
- Successfully uploaded test-article.txt
- Reverse-engineered .i1/.z1 companion file format
- Built TUI file browser and upload script
- Identified `/edit` as standard ESP32 FSBrowser (not custom XTEINK code)
- iOS Shortcut testing: discovered UTF-16 encoding issue from Shortcuts
- Systematic encoding tests: UTF-16+BOM is the problem (UTF-16 without BOM works!)
- Root cause: device mishandles BOM, iOS Shortcuts outputs UTF-16LE+BOM
