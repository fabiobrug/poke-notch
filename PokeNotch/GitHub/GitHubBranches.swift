//
//  GitHubBranches.swift
//  PokeNotch
//
//  Commits on any branch. GitHub's commit search only looks at default branches, so
//  the repositories pushed to lately are read branch by branch. The same work reaching
//  the default branch later, rebased or squashed, must not count a second time.
//

import CryptoKit
import Foundation

/// A repository the token can see, and when anything was last pushed to it.
nonisolated struct GitHubPushedRepo: Codable, Sendable, Equatable {
    let fullName: String
    let pushedAt: Date?

    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
        case pushedAt = "pushed_at"
    }
}

/// A pull request: which commit it became when it was merged.
nonisolated struct GitHubPullRequest: Codable, Sendable {
    let mergeCommitSHA: String?
    enum CodingKeys: String, CodingKey { case mergeCommitSHA = "merge_commit_sha" }
}

nonisolated struct GitHubCommitID: Codable, Sendable { let sha: String }

/// GraphQL's answer: the account's id.
nonisolated struct GitHubViewerAnswer: Codable, Sendable {
    let data: Payload?
    nonisolated struct Payload: Codable, Sendable { let viewer: Viewer }
    nonisolated struct Viewer: Codable, Sendable { let id: String }
}

/// GraphQL's answer: one repository's branches, with the user's commits on each.
nonisolated struct GitHubBranchesAnswer: Codable, Sendable {
    let data: Payload?

    nonisolated struct Payload: Codable, Sendable { let repository: Repository? }
    nonisolated struct Repository: Codable, Sendable { let refs: Refs? }
    nonisolated struct Refs: Codable, Sendable {
        let pageInfo: PageInfo
        let nodes: [Ref]
    }
    nonisolated struct PageInfo: Codable, Sendable {
        let hasNextPage: Bool
        let endCursor: String?
    }
    nonisolated struct Ref: Codable, Sendable { let target: Target? }
    nonisolated struct Target: Codable, Sendable { let history: History? }
    nonisolated struct History: Codable, Sendable { let nodes: [Commit] }
    nonisolated struct Commit: Codable, Sendable {
        let oid: String
        let authoredDate: Date
        let message: String
        let author: Author?
        let parents: Parents
    }
    nonisolated struct Author: Codable, Sendable {
        let name: String?
        let email: String?
    }
    nonisolated struct Parents: Codable, Sendable { let totalCount: Int }

    /// The user's own commits, once each however many branches have them. Merges are left
    /// out, and so is anything written before `since`: a rebase gives old work a new id.
    func commits(repository: String, since: Date) -> [GitHubCommit] {
        var seen = Set<String>()
        return (data?.repository?.refs?.nodes ?? [])
            .flatMap { $0.target?.history?.nodes ?? [] }
            .filter { $0.parents.totalCount < 2 && $0.authoredDate >= since && seen.insert($0.oid).inserted }
            .map {
                GitHubCommit(sha: $0.oid, repository: repository, authorName: $0.author?.name ?? "",
                             authorEmail: $0.author?.email ?? "", message: $0.message, date: $0.authoredDate)
            }
    }
}

extension GitHubCommit {
    private nonisolated var title: String {
        String(message.split(separator: "\n", omittingEmptySubsequences: false).first ?? "")
    }

    /// What stays the same when git rewrites a commit (rebase, amend, cherry-pick): when it
    /// was written and its title. The title is hashed, so no commit text is stored.
    nonisolated var workKey: String {
        let hash = SHA256.hash(data: Data(title.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        return "\(Int(date.timeIntervalSince1970)):\(hash)"
    }

    /// The pull request in "Title (#12)", the title GitHub gives a squash merge.
    nonisolated var squashedPullRequest: Int? {
        guard title.hasSuffix(")"), let open = title.range(of: "(#", options: .backwards) else { return nil }
        return Int(title[open.upperBound...].dropLast())
    }
}

extension GitHubCommitProcessor {
    /// Leaves out work already paid for under another id. `known` are the saved keys;
    /// commits in `all` that were already processed add theirs.
    nonisolated static func withoutRepeatedWork(_ awardable: [GitHubCommit], all: [GitHubCommit],
                                                processedSHAs: Set<String>, known: Set<String>) -> [GitHubCommit] {
        var keys = known
        for commit in all where processedSHAs.contains(commit.sha) { keys.insert(commit.workKey) }
        return awardable.filter { keys.insert($0.workKey).inserted }
    }

    /// Keys old enough that their commits can't come back (they're before the baseline).
    nonisolated static func pruned(_ keys: Set<String>, before: Date) -> Set<String> {
        keys.filter { (Int($0.prefix { $0 != ":" }) ?? 0) >= Int(before.timeIntervalSince1970) }
    }
}

extension GitHubClient {
    /// Repositories pushed to since `since`, on any branch (own, collaborator, organizations).
    func recentlyPushedRepos(since: Date) async throws -> [GitHubPushedRepo] {
        try await get("/user/repos?sort=pushed&direction=desc&per_page=100", as: [GitHubPushedRepo].self)
            .filter { ($0.pushedAt ?? .distantPast) >= since }
    }

    /// The account's id in GraphQL.
    func viewerID() async throws -> String {
        let answer = try await graphQL("{viewer{id}}", variables: [:], as: GitHubViewerAnswer.self)
        guard let id = answer.data?.viewer.id else { throw NetworkError.decoding("viewer") }
        return id
    }

    /// The user's commits since `since` on every branch of a repository.
    func branchCommits(repository: String, authorID: String, since: Date) async throws -> [GitHubCommit] {
        let parts = repository.split(separator: "/")
        guard parts.count == 2 else { throw NetworkError.invalidURL(repository) }
        let query = """
        query($owner:String!,$name:String!,$id:ID!,$since:GitTimestamp!,$after:String){\
        repository(owner:$owner,name:$name){refs(refPrefix:"refs/heads/",first:50,after:$after){\
        pageInfo{hasNextPage endCursor} nodes{target{... on Commit{\
        history(author:{id:$id},since:$since,first:100){nodes{\
        oid authoredDate message author{name email} parents{totalCount}}}}}}}}}
        """
        var result: [GitHubCommit] = []
        var seen = Set<String>()
        var cursor: String?
        for _ in 0..<6 { // up to 300 branches
            var variables = ["owner": String(parts[0]), "name": String(parts[1]), "id": authorID,
                             "since": ISO8601DateFormatter().string(from: since)]
            variables["after"] = cursor
            let answer = try await graphQL(query, variables: variables, as: GitHubBranchesAnswer.self)
            guard let refs = answer.data?.repository?.refs else { throw NetworkError.decoding(repository) }
            result += answer.commits(repository: repository, since: since).filter { seen.insert($0.sha).inserted }
            guard refs.pageInfo.hasNextPage, let next = refs.pageInfo.endCursor else { break }
            cursor = next
        }
        return result
    }

    /// The commits of a pull request, if `sha` is the single commit it was squashed into.
    func commitsSquashed(into sha: String, repository: String, pullRequest: Int) async throws -> [String] {
        let pull = try await get("/repos/\(repository)/pulls/\(pullRequest)", as: GitHubPullRequest.self)
        guard pull.mergeCommitSHA == sha else { return [] }
        return try await get("/repos/\(repository)/pulls/\(pullRequest)/commits?per_page=100", as: [GitHubCommitID].self)
            .map(\.sha)
    }
}
