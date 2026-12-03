//
//  NetworkClient.swift
//  PokeNotch
//
//  Small reusable async URLSession wrapper: timeout, HTTP status validation,
//  decoding, bounded retry with backoff, and cooperative cancellation.
//

import Foundation

nonisolated enum NetworkError: Error, LocalizedError, Sendable {
    case invalidURL(String)
    case http(status: Int)
    case transport(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL(let s): "Invalid URL: \(s)"
        case .http(let status): "HTTP \(status)"
        case .transport(let m): "Network error: \(m)"
        case .decoding(let m): "Decoding error: \(m)"
        }
    }

    /// Retrying only helps for transient failures.
    var isRetryable: Bool {
        switch self {
        case .http(let status): status == 429 || (500...599).contains(status)
        case .transport: true
        case .invalidURL, .decoding: false
        }
    }
}

actor NetworkClient {
    private let session: URLSession
    private let maxRetries: Int

    init(timeout: TimeInterval = 20, maxRetries: Int = 2) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout * 2
        config.waitsForConnectivity = false
        // We manage our own on-disk cache with TTL; avoid the URL cache double-storing.
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        self.session = URLSession(configuration: config)
        self.maxRetries = max(0, maxRetries)
    }

    /// Fetch raw bytes with status validation and bounded retry.
    func data(from url: URL) async throws -> Data {
        try await data(for: URLRequest(url: url))
    }

    /// Fetch raw bytes for a full request (headers, method) with status validation
    /// and bounded retry.
    func data(for request: URLRequest) async throws -> Data {
        try await response(for: request).0
    }

    /// Same, with the response's headers (names in lower case).
    func response(for request: URLRequest) async throws -> (Data, [String: String]) {
        var attempt = 0
        while true {
            try Task.checkCancellation()
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw NetworkError.transport("Non-HTTP response")
                }
                guard (200...299).contains(http.statusCode) else {
                    throw NetworkError.http(status: http.statusCode)
                }
                var headers: [String: String] = [:]
                for (name, value) in http.allHeaderFields {
                    headers[String(describing: name).lowercased()] = String(describing: value)
                }
                return (data, headers)
            } catch let error as NetworkError where error.isRetryable && attempt < maxRetries {
                attempt += 1
                try await backoff(attempt)
            } catch let error as URLError {
                if error.code == .cancelled { throw CancellationError() }
                if attempt < maxRetries {
                    attempt += 1
                    try await backoff(attempt)
                } else {
                    throw NetworkError.transport(error.localizedDescription)
                }
            }
        }
    }

    /// Fetch and decode JSON.
    func decode<T: Decodable & Sendable>(_ type: T.Type, from url: URL) async throws -> T {
        let data = try await data(from: url)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw NetworkError.decoding("\(T.self): \(error)")
        }
    }

    private func backoff(_ attempt: Int) async throws {
        // 0.4s, 0.8s, 1.6s ... capped.
        let seconds = min(0.4 * pow(2, Double(attempt - 1)), 4.0)
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
