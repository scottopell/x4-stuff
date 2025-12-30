//
//  X4Uploader.swift
//  ArticleToXTC
//
//  Manages communication with XTEINK X4 via HTTP (ESP32 FSBrowser API)
//

import Foundation

// MARK: - X4 Device Communication

/// Handles all HTTP communication with the X4 e-reader device.
/// The X4 uses the standard ESP32 FSBrowser API pattern.
@MainActor
class X4Device: ObservableObject {

    @Published var host: String {
        didSet { UserDefaults.standard.set(host, forKey: "x4Host") }
    }
    @Published var isConnected: Bool = false
    @Published var connectionError: String?
    @Published var storageInfo: StorageInfo?

    init() {
        self.host = UserDefaults.standard.string(forKey: "x4Host") ?? "192.168.0.176"
    }

    // MARK: - Connection Management

    /// Check if X4 is reachable and update connection status
    @discardableResult
    func checkConnection() async -> Bool {
        connectionError = nil

        guard let url = URL(string: "http://\(host)/status") else {
            connectionError = "Invalid host address"
            isConnected = false
            return false
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 5

        do {
            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                connectionError = "Invalid response"
                isConnected = false
                return false
            }

            if httpResponse.statusCode == 200 {
                // Parse storage info if available
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    // API returns totalBytes/usedBytes as floats (scientific notation)
                    let total = (json["totalBytes"] as? Double).map { Int64($0) } ?? 0
                    let used = (json["usedBytes"] as? Double).map { Int64($0) } ?? 0
                    storageInfo = StorageInfo(
                        totalBytes: total,
                        usedBytes: used,
                        freeBytes: total - used
                    )
                }
                isConnected = true
                return true
            } else {
                connectionError = "Device returned HTTP \(httpResponse.statusCode)"
                isConnected = false
                return false
            }
        } catch let error as URLError {
            switch error.code {
            case .timedOut:
                connectionError = "Connection timed out. Is the X4 in Upload mode?"
            case .cannotConnectToHost:
                connectionError = "Cannot connect to \(host). Check IP address."
            case .networkConnectionLost:
                connectionError = "Network connection lost"
            case .notConnectedToInternet:
                connectionError = "Not connected to network"
            default:
                connectionError = error.localizedDescription
            }
            isConnected = false
            return false
        } catch {
            connectionError = error.localizedDescription
            isConnected = false
            return false
        }
    }

    // MARK: - File Operations

    /// List directory contents
    func listDirectory(_ path: String = "/") async throws -> [FileEntry] {
        guard let url = URL(string: "http://\(host)/list?dir=\(path.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? path)") else {
            throw X4Error.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw X4Error.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw X4Error.httpError(statusCode: httpResponse.statusCode)
        }

        guard let jsonArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw X4Error.parseError("Invalid JSON response")
        }

        return jsonArray.compactMap { dict -> FileEntry? in
            guard let name = dict["name"] as? String else { return nil }
            // Size is returned as a string in the API
            let sizeStr = dict["size"] as? String ?? "0"
            let size = Int64(sizeStr) ?? 0
            let isDir = dict["type"] as? String == "dir"
            return FileEntry(name: name, size: size, isDirectory: isDir, path: path == "/" ? "/\(name)" : "\(path)/\(name)")
        }.sorted { entry1, entry2 in
            // Directories first, then alphabetically
            if entry1.isDirectory != entry2.isDirectory {
                return entry1.isDirectory
            }
            return entry1.name.localizedCaseInsensitiveCompare(entry2.name) == .orderedAscending
        }
    }

    /// Upload file to device
    func upload(data: Data, filename: String, path: String = "/") async throws {
        let fullPath = path == "/" ? "/\(filename)" : "\(path)/\(filename)"

        guard let url = URL(string: "http://\(host)/edit") else {
            throw X4Error.invalidURL
        }

        let boundary = UUID().uuidString
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120 // Large files need more time

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"data\"; filename=\"\(fullPath)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body

        let (_, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw X4Error.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw X4Error.httpError(statusCode: httpResponse.statusCode)
        }
    }

    /// Delete file or directory from device
    /// For directories, recursively deletes all contents first
    func deleteFile(path: String, isDirectory: Bool = false) async throws {
        if isDirectory {
            try await deleteDirectoryRecursive(path: path)
        } else {
            try await deleteItem(path: path, isDirectory: false)
        }
    }

    /// Delete a single item (file or empty directory)
    private func deleteItem(path: String, isDirectory: Bool) async throws {
        guard let url = URL(string: "http://\(host)/edit") else {
            throw X4Error.invalidURL
        }

        // Directories require trailing slash
        let deletePath = isDirectory && !path.hasSuffix("/") ? path + "/" : path

        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "path=\(deletePath.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? deletePath)".data(using: .utf8)
        request.timeoutInterval = 10

        let (_, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw X4Error.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw X4Error.httpError(statusCode: httpResponse.statusCode)
        }
    }

    /// Recursively delete directory and all its contents
    private func deleteDirectoryRecursive(path: String) async throws {
        // List contents
        let contents = try await listDirectory(path)

        // Delete all contents (files first, then subdirectories)
        for item in contents {
            if item.isDirectory {
                try await deleteDirectoryRecursive(path: item.path)
            } else {
                try await deleteItem(path: item.path, isDirectory: false)
            }
        }

        // Now delete the empty directory
        try await deleteItem(path: path, isDirectory: true)
    }

    /// Create empty file or directory
    func createFile(path: String) async throws {
        guard let url = URL(string: "http://\(host)/edit") else {
            throw X4Error.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "path=\(path.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? path)".data(using: .utf8)
        request.timeoutInterval = 10

        let (_, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw X4Error.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw X4Error.httpError(statusCode: httpResponse.statusCode)
        }
    }

    /// Download file from device
    func downloadFile(path: String) async throws -> Data {
        guard let url = URL(string: "http://\(host)\(path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path)") else {
            throw X4Error.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 60

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw X4Error.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw X4Error.httpError(statusCode: httpResponse.statusCode)
        }

        return data
    }
}

// MARK: - Data Types

struct FileEntry: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let size: Int64
    let isDirectory: Bool
    let path: String

    var formattedSize: String {
        if isDirectory { return "—" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    var icon: String {
        if isDirectory { return "folder.fill" }
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "txt": return "doc.text"
        case "epub": return "book"
        case "pdf": return "doc.richtext"
        case "xtc": return "rectangle.stack"
        case "png", "jpg", "jpeg", "gif", "bmp": return "photo"
        default: return "doc"
        }
    }
}

struct StorageInfo {
    let totalBytes: Int64
    let usedBytes: Int64
    let freeBytes: Int64

    var formattedTotal: String {
        ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }

    var formattedFree: String {
        ByteCountFormatter.string(fromByteCount: freeBytes, countStyle: .file)
    }

    var usagePercent: Double {
        guard totalBytes > 0 else { return 0 }
        return Double(usedBytes) / Double(totalBytes)
    }
}

enum X4Error: LocalizedError {
    case invalidURL
    case invalidResponse
    case httpError(statusCode: Int)
    case parseError(String)
    case notConnected
    case timeout

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid X4 URL"
        case .invalidResponse:
            return "Invalid response from X4"
        case .httpError(let code):
            return "X4 returned HTTP \(code)"
        case .parseError(let detail):
            return "Parse error: \(detail)"
        case .notConnected:
            return "Not connected to X4. Enable Upload mode on device."
        case .timeout:
            return "Connection timed out"
        }
    }
}

// MARK: - Legacy Support (for external compatibility)

@MainActor
struct X4Uploader {
    static var defaultHost = "192.168.0.176"

    static func upload(data: Data, filename: String, host: String? = nil) async throws -> Bool {
        let device = X4Device()
        device.host = host ?? defaultHost
        try await device.upload(data: data, filename: filename)
        return true
    }

    static func checkConnection(host: String? = nil) async -> Bool {
        let device = X4Device()
        device.host = host ?? defaultHost
        return await device.checkConnection()
    }

    enum UploadError: LocalizedError {
        case invalidURL
        case invalidResponse
        case httpError(statusCode: Int)

        var errorDescription: String? {
            switch self {
            case .invalidURL: return "Invalid X4 URL"
            case .invalidResponse: return "Invalid response from X4"
            case .httpError(let code): return "X4 returned HTTP \(code)"
            }
        }
    }
}
