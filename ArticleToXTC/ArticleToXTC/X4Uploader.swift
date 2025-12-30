//
//  X4Uploader.swift
//  ArticleToXTC
//
//  Uploads XTC files to XTEINK X4 via HTTP
//

import Foundation

struct X4Uploader {

    /// Default X4 IP (user configurable)
    static var defaultHost = "192.168.0.176"

    /// Upload XTC data to X4 device
    static func upload(data: Data, filename: String, host: String? = nil) async throws -> Bool {
        let targetHost = host ?? defaultHost
        guard let url = URL(string: "http://\(targetHost)/edit") else {
            throw UploadError.invalidURL
        }

        // Build multipart form data
        let boundary = UUID().uuidString
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60

        var body = Data()

        // File field
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"data\"; filename=\"/\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body

        let (_, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw UploadError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw UploadError.httpError(statusCode: httpResponse.statusCode)
        }

        return true
    }

    /// Check if X4 is reachable
    static func checkConnection(host: String? = nil) async -> Bool {
        let targetHost = host ?? defaultHost
        guard let url = URL(string: "http://\(targetHost)/status") else {
            return false
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 5

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    enum UploadError: LocalizedError {
        case invalidURL
        case invalidResponse
        case httpError(statusCode: Int)

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Invalid X4 URL"
            case .invalidResponse:
                return "Invalid response from X4"
            case .httpError(let code):
                return "X4 returned HTTP \(code)"
            }
        }
    }
}
