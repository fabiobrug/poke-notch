//
//  GitHubClient.swift
//  PokeNotch
//
//  Minimal async client for the GitHub REST API. Auth is a Personal Access Token
//  (kept in the Keychain by GitHubService; this client only holds it in memory).
//  Transport is injectable so tests never hit real GitHub.
//

import Foundation

nonisolated protocol GitHubTransport: Sendable {
    func data(for request: URLRequest) async throws -> Data
    /// The data and the response's headers (names in lower case).
    func response(for request: URLRequest) async throws -> (Data, [String: String])
}

extension GitHubTransport {
    nonisolated func response(for request: URLRequest) async throws -> (Data, [String: String]) {
        (try await data(for: request), [:])
    }
}

extension NetworkClient: GitHubTransport {}

/// Whether a token can see the user's private and organization repositories.
nonisolated enum GitHubTokenAccess: Equatable, Sendable {
    case full
    /// A classic token without the repo scope: private repositories are invisible to it.
    case noPrivateRepositories
    /// A fine-grained token: it only sees the repositories of one owner.
    case oneOwnerOnly
    case unknown

    /// `scopes` is GitHub's X-OAuth-Scopes header, which only classic tokens get.
    static func evaluate(token: String, scopes: String?) -> GitHubTokenAccess {
        if token.hasPrefix("github_pat_") { return .oneOwnerOnly }
        guard let scopes else { return .unknown }
        let list = scopes.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        return list.contains("repo") ? .full : .noPrivateRepositories
    }

    /// What to tell the player (nil when there's nothing wrong).
    var warning: String? {
        switch self {
        case .full, .unknown:
            nil
        case .noPrivateRepositories:
            "This token doesn't have the **repo** scope, so commits in private repositories, including your organizations', don't count. Create a new token below and connect it."
        case .oneOwnerOnly:
            "This is a fine-grained token: it only sees one owner's repositories, so commits in your other organizations don't count. Create a classic token below and connect it."
        }
    }
}

actor GitHubClient {
    static let apiBase = URL(string: "https://api.github.com")!

    private let transport: GitHubTransport
    private let decoder: JSONDecoder
    private var token: String?

    init(transport: GitHubTransport = NetworkClient(), token: String? = nil) {
        self.transport = transport
        self.token = token
        self.decoder = Self.makeDecoder()
    }

    /// A decoder tolerant of GitHub's mixed date formats: plain internet dates
    /// (events: `...Z`) and fractional-second dates (search commits:
    /// `...T15:14:54.000-03:00`). The stock `.iso8601` strategy rejects the latter.
    nonisolated static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        decoder.dateDecodingStrategy = .custom { d in
            let raw = try d.singleValueContainer().decode(String.self)
            if let date = withFraction.date(from: raw) ?? plain.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: try d.singleValueContainer(),
                debugDescription: "Unparseable ISO8601 date: \(raw)")
        }
        return decoder
    }

    func setToken(_ token: String?) {
        self.token = token
    }

    func currentUser() async throws -> GitHubUser {
        try await get("/user", as: GitHubUser.self)
    }

    /// The account the token belongs to, and what the token can see.
    func account() async throws -> (user: GitHubUser, access: GitHubTokenAccess) {
        let (user, headers) = try await getWithHeaders("/user", as: GitHubUser.self)
        return (user, GitHubTokenAccess.evaluate(token: token ?? "", scopes: headers["x-oauth-scopes"]))
    }

    /// Recent events for a user; PushEvents carry the commits we award XP for.
    func events(username: String, perPage: Int = 100) async throws -> [GitHubEvent] {
        try await get("/users/\(username)/events?per_page=\(perPage)", as: [GitHubEvent].self)
    }

    /// Commits authored by `author`, newest first, optionally bounded to on/after
    /// `sinceDay` (YYYY-MM-DD). Includes private repos the token can read. This is
    /// the source of truth for commit XP — the events feed omits the commit list.
    func searchCommits(author: String, sinceDay: String? = nil,
                       page: Int = 1, perPage: Int = 100) async throws -> GitHubCommitSearch {
        var q = "author:\(author)"
        if let sinceDay { q += " author-date:>=\(sinceDay)" }
        let encodedQ = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        return try await get(
            "/search/commits?q=\(encodedQ)&sort=author-date&order=desc&per_page=\(perPage)&page=\(page)",
            as: GitHubCommitSearch.self)
    }

    /// Issues / pull requests matching a search query (first page, newest first).
    func searchIssues(query: String, perPage: Int = 50) async throws -> GitHubIssueSearch {
        let encodedQ = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        return try await get("/search/issues?q=\(encodedQ)&sort=updated&order=desc&per_page=\(perPage)",
                             as: GitHubIssueSearch.self)
    }

    /// The user's recent events (newest first): the commit check reads the last push.
    func recentPushes(username: String) async throws -> [GitHubPushProbe] {
        try await get("/users/\(username)/events?per_page=30", as: [GitHubPushProbe].self)
            .filter { $0.type == "PushEvent" }
    }

    /// A repository's default branch (nil-safe decode of just what the check needs).
    func repoInfo(fullName: String) async throws -> GitHubRepoInfo {
        try await get("/repos/\(fullName)", as: GitHubRepoInfo.self)
    }

    /// One commit with the GitHub account its email maps to.
    func commitDetail(repo: String, sha: String) async throws -> GitHubCommitDetail {
        try await get("/repos/\(repo)/commits/\(sha)", as: GitHubCommitDetail.self)
    }

    /// A repository's metadata (its primary language drives encounter habitats).
    func repository(fullName: String) async throws -> GitHubRepository {
        try await get("/repos/\(fullName)", as: GitHubRepository.self)
    }

    func get<T: Decodable & Sendable>(_ path: String, as type: T.Type) async throws -> T {
        try await getWithHeaders(path, as: type).0
    }

    private func getWithHeaders<T: Decodable & Sendable>(_ path: String, as type: T.Type) async throws -> (T, [String: String]) {
        guard let url = URL(string: path, relativeTo: Self.apiBase) else {
            throw NetworkError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("PokeNotch", forHTTPHeaderField: "User-Agent")
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        return try await send(request, as: type)
    }

    /// Asks GitHub's GraphQL API.
    func graphQL<T: Decodable & Sendable>(_ query: String, variables: [String: String], as type: T.Type) async throws -> T {
        var request = URLRequest(url: Self.apiBase.appendingPathComponent("graphql"))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("PokeNotch", forHTTPHeaderField: "User-Agent")
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return try await send(request, as: type).0
    }

    private func send<T: Decodable & Sendable>(_ request: URLRequest, as type: T.Type) async throws -> (T, [String: String]) {
        let (data, headers) = try await transport.response(for: request)
        do {
            return (try decoder.decode(T.self, from: data), headers)
        } catch {
            throw NetworkError.decoding("\(T.self): \(error)")
        }
    }
}
