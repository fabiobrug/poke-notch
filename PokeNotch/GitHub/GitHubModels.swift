//
//  GitHubModels.swift
//  PokeNotch
//
//  Codable subset of the GitHub REST API + the value types PokeNotch derives from
//  it. Only commit identifiers and basic repo metadata (needed to prevent duplicate
//  XP) are ever stored.
//

import Foundation

nonisolated struct GitHubUser: Codable, Sendable {
    let login: String
    let avatarURL: String?
    let name: String?

    enum CodingKeys: String, CodingKey {
        case login, name
        case avatarURL = "avatar_url"
    }
}

nonisolated struct GitHubEvent: Codable, Sendable {
    let type: String?
    let createdAt: Date?
    let repo: Repo?
    let payload: Payload?

    enum CodingKeys: String, CodingKey {
        case type, repo, payload
        case createdAt = "created_at"
    }

    nonisolated struct Repo: Codable, Sendable {
        let name: String
    }

    nonisolated struct Payload: Codable, Sendable {
        let commits: [Commit]?
    }

    nonisolated struct Commit: Codable, Sendable {
        let sha: String
        let message: String
        let author: Author

        nonisolated struct Author: Codable, Sendable {
            let email: String?
            let name: String?
        }
    }
}

/// Response of `GET /search/commits` — the reliable source of a user's commits
/// (the events feed omits the per-commit list, so it can't be used for counting).
nonisolated struct GitHubCommitSearch: Codable, Sendable {
    let totalCount: Int
    let items: [Item]

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case items
    }

    nonisolated struct Item: Codable, Sendable {
        let sha: String
        let commit: CommitInfo
        let repository: Repo

        nonisolated struct CommitInfo: Codable, Sendable {
            let message: String
            let author: Author

            nonisolated struct Author: Codable, Sendable {
                let name: String?
                let email: String?
                let date: Date?
            }
        }

        nonisolated struct Repo: Codable, Sendable {
            let fullName: String
            enum CodingKeys: String, CodingKey { case fullName = "full_name" }
        }
    }
}

/// A commit PokeNotch may award XP for. Committed date is approximated by the
/// event time (the events feed doesn't carry per-commit timestamps).
/// `search/issues` results (pull requests and issues).
nonisolated struct GitHubIssueSearch: Codable, Sendable {
    let totalCount: Int
    let items: [Item]

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case items
    }

    nonisolated struct Item: Codable, Sendable {
        let id: Int
        let number: Int
        let title: String
        let repositoryURL: String?

        enum CodingKeys: String, CodingKey {
            case id, number, title
            case repositoryURL = "repository_url"
        }

        /// "owner/repo" from ".../repos/owner/repo".
        var repository: String? {
            guard let url = repositoryURL, let range = url.range(of: "/repos/") else { return nil }
            return String(url[range.upperBound...])
        }
    }
}

nonisolated struct GitHubRepository: Codable, Sendable {
    let fullName: String
    let language: String?

    enum CodingKeys: String, CodingKey {
        case language
        case fullName = "full_name"
    }
}

/// The kinds of GitHub work PokeNotch rewards beyond commits.
nonisolated enum GitHubActivityKind: String, Sendable, CaseIterable {
    case pullRequestMerged = "pr"
    case review = "review"
    case issueClosed = "issue"

    func key(itemID: Int) -> String { "\(rawValue):\(itemID)" }

    /// GitHub search query for this kind since `sinceDay` (YYYY-MM-DD).
    func queries(username: String, sinceDay: String) -> [String] {
        switch self {
        case .pullRequestMerged:
            ["type:pr author:\(username) is:merged merged:>=\(sinceDay)"]
        case .review:
            ["type:pr reviewed-by:\(username) -author:\(username) updated:>=\(sinceDay)"]
        case .issueClosed:
            ["type:issue is:closed assignee:\(username) closed:>=\(sinceDay)",
             "type:issue is:closed author:\(username) closed:>=\(sinceDay)"]
        }
    }
}

nonisolated struct GitHubCommit: Sendable, Equatable {
    let sha: String
    let repository: String
    let authorName: String
    let authorEmail: String
    let message: String
    let date: Date
}

/// Pure extraction + dedup logic (unit tested; no network).
nonisolated enum GitHubCommitProcessor {
    static func commits(from events: [GitHubEvent]) -> [GitHubCommit] {
        var result: [GitHubCommit] = []
        for event in events where event.type == "PushEvent" {
            let repo = event.repo?.name ?? "unknown"
            let date = event.createdAt ?? Date(timeIntervalSince1970: 0)
            for commit in event.payload?.commits ?? [] {
                result.append(GitHubCommit(
                    sha: commit.sha,
                    repository: repo,
                    authorName: commit.author.name ?? "",
                    authorEmail: commit.author.email ?? "",
                    message: commit.message,
                    date: date
                ))
            }
        }
        return result
    }

    /// Maps `search/commits` items into awardable commits.
    static func commits(fromSearch items: [GitHubCommitSearch.Item]) -> [GitHubCommit] {
        items.map { item in
            GitHubCommit(
                sha: item.sha,
                repository: item.repository.fullName,
                authorName: item.commit.author.name ?? "",
                authorEmail: item.commit.author.email ?? "",
                message: item.commit.message,
                date: item.commit.author.date ?? Date(timeIntervalSince1970: 0)
            )
        }
    }

    /// New, awardable commits: not already processed, deduped by SHA, and (by
    /// default) excluding bot commits and merge commits.
    static func newAwardable(
        commits: [GitHubCommit],
        processedSHAs: Set<String>,
        skipMerges: Bool = true,
        skipBots: Bool = true
    ) -> [GitHubCommit] {
        var seen = Set<String>()
        var result: [GitHubCommit] = []
        for commit in commits {
            guard !processedSHAs.contains(commit.sha), !seen.contains(commit.sha) else { continue }
            if skipMerges, commit.message.hasPrefix("Merge ") { continue }
            if skipBots, isBot(commit.authorName) { continue }
            seen.insert(commit.sha)
            result.append(commit)
        }
        return result
    }

    static func isBot(_ authorName: String) -> Bool {
        let lower = authorName.lowercased()
        return lower.hasSuffix("[bot]") || lower == "github-actions" || lower.contains("dependabot")
    }
}
