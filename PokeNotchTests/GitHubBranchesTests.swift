//
//  GitHubBranchesTests.swift
//  PokeNotchTests
//
//  Commits count on any branch, and the same work never counts twice.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

private let author = #"{"name":"Kizz","email":"k@x.com"}"#

/// One GitHub repository with whatever commits a test puts on its branches.
private nonisolated final class FakeRepo: GitHubTransport, @unchecked Sendable {
    struct Commit { var sha: String; var title: String; var date: Date; var parents = 1 }

    private let lock = NSLock()
    private var _branches: [[Commit]] = []
    private var _main: [Commit] = []
    private var _pushedAt = Date()
    private var _scans = 0
    private var _branchesFail = false
    private var _squash: (number: Int, sha: String, parts: [String])?

    var branches: [[Commit]] { get { lock.withLock { _branches } } set { lock.withLock { _branches = newValue } } }
    var main: [Commit] { get { lock.withLock { _main } } set { lock.withLock { _main = newValue } } }
    var branchesFail: Bool { get { lock.withLock { _branchesFail } } set { lock.withLock { _branchesFail = newValue } } }
    var squash: (number: Int, sha: String, parts: [String])? { get { lock.withLock { _squash } } set { lock.withLock { _squash = newValue } } }
    var scans: Int { lock.withLock { _scans } }
    func push() { lock.withLock { _pushedAt = _pushedAt.addingTimeInterval(60) } }

    func data(for request: URLRequest) async throws -> Data {
        let path = request.url?.path ?? ""
        let iso = ISO8601DateFormatter()
        switch path {
        case "/user":
            return Data(#"{"login":"kizz","id":1,"avatar_url":"https://example.com/a.png"}"#.utf8)
        case "/user/repos":
            let at = lock.withLock { _pushedAt }
            return Data(#"[{"full_name":"Org/app","pushed_at":"\#(iso.string(from: at))"}]"#.utf8)
        case "/search/commits":
            let items = main.map { c in
                #"{"sha":"\#(c.sha)","commit":{"message":"\#(c.title)","author":{"name":"Kizz","email":"k@x.com","date":"\#(iso.string(from: c.date))"}},"repository":{"full_name":"Org/app"}}"#
            }
            return Data(#"{"total_count":\#(items.count),"items":[\#(items.joined(separator: ","))]}"#.utf8)
        case "/graphql":
            let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
            if body.contains("viewer") { return Data(#"{"data":{"viewer":{"id":"U_1"}}}"#.utf8) }
            if branchesFail { throw NetworkError.http(status: 502) }
            lock.withLock { _scans += 1 }
            let nodes = (branches + [main]).map { list in
                let commits = list.map { c in
                    #"{"oid":"\#(c.sha)","authoredDate":"\#(iso.string(from: c.date))","message":"\#(c.title)","author":\#(author),"parents":{"totalCount":\#(c.parents)}}"#
                }
                return #"{"target":{"history":{"nodes":[\#(commits.joined(separator: ","))]}}}"#
            }
            return Data(#"{"data":{"repository":{"refs":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[\#(nodes.joined(separator: ","))]}}}}"#.utf8)
        default:
            if path.hasPrefix("/search/") { return Data(#"{"total_count":0,"items":[]}"#.utf8) }
            if let squash, path == "/repos/Org/app/pulls/\(squash.number)" {
                return Data(#"{"merge_commit_sha":"\#(squash.sha)"}"#.utf8)
            }
            if let squash, path == "/repos/Org/app/pulls/\(squash.number)/commits" {
                return Data("[\(squash.parts.map { #"{"sha":"\#($0)"}"# }.joined(separator: ","))]".utf8)
            }
            if path.contains("/pulls/") { throw NetworkError.http(status: 404) }
            return Data(#"{"full_name":"Org/app","language":"Swift"}"#.utf8)
        }
    }
}

@MainActor
struct GitHubBranchesTests {
    private let today = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 3600).rounded())

    private func connected(_ repo: FakeRepo) async throws -> (GitHubService, GameStore) {
        let (game, _) = try makeStore()
        let store = MemorySecretStore()
        store.set("ghp_a", for: .githubToken)
        game.xp.gameSettings().githubUsername = "kizz"
        let github = GitHubService(game: game, vault: GitHubTokenVault(store: store), transport: repo)
        await github.unlock()
        return (github, game)
    }

    private func count(_ game: GameStore) -> Int { game.xp.playerProgress().lifetimeCommits }

    @Test func aBranchCountsBeforeAndAfterItsMerge() async throws {
        let repo = FakeRepo()
        let work = FakeRepo.Commit(sha: "a1", title: "feat: login", date: today)
        repo.branches = [[work], [work]] // two branches share it
        let (github, game) = try await connected(repo)
        #expect(count(game) == 1)
        repo.main = [work, .init(sha: "m1", title: "Merge pull request #1", date: today, parents: 2)]
        repo.push()
        await github.syncNow()
        #expect(count(game) == 1)
        github.stop()
    }

    @Test func aRebaseOrAmendIsTheSameWork() async throws {
        let repo = FakeRepo()
        repo.branches = [[.init(sha: "a1", title: "feat: login", date: today)]]
        let (github, game) = try await connected(repo)
        repo.branches = [[.init(sha: "a2", title: "feat: login", date: today)]]
        repo.main = [.init(sha: "a3", title: "feat: login", date: today)]
        repo.push()
        await github.syncNow()
        #expect(count(game) == 1)
        // Different work written in the same second still counts.
        repo.main.append(.init(sha: "b1", title: "fix: logout", date: today))
        repo.push()
        await github.syncNow()
        #expect(count(game) == 2)
        github.stop()
    }

    @Test func aSquashOfCountedCommitsIsTheSameWork() async throws {
        let repo = FakeRepo()
        repo.branches = [[.init(sha: "a1", title: "wip", date: today), .init(sha: "a2", title: "done", date: today)]]
        let (github, game) = try await connected(repo)
        #expect(count(game) == 2)
        repo.branches = []
        repo.main = [.init(sha: "s1", title: "Login (#7)", date: today.addingTimeInterval(60))]
        repo.squash = (7, "s1", ["a1", "a2"])
        repo.push()
        await github.syncNow()
        await github.syncNow()
        #expect(count(game) == 2)
        github.stop()
    }

    @Test func aSquashNobodyCountedCounts() async throws {
        let repo = FakeRepo()
        repo.main = [.init(sha: "s1", title: "Login (#7)", date: today), .init(sha: "s2", title: "Fix (#99)", date: today)]
        repo.squash = (7, "s1", ["x1"])
        let (github, game) = try await connected(repo)
        #expect(count(game) == 2)
        github.stop()
    }

    @Test func oldWorkAndMergesOnABranchDoNotCount() async throws {
        let repo = FakeRepo()
        repo.branches = [[.init(sha: "o1", title: "old", date: today.addingTimeInterval(-30 * 86_400)),
                          .init(sha: "m1", title: "Bring main in", date: today, parents: 2)]]
        let (github, game) = try await connected(repo)
        #expect(count(game) == 0)
        github.stop()
    }

    @Test func anUnchangedRepositoryIsReadOnce() async throws {
        let repo = FakeRepo()
        let (github, _) = try await connected(repo)
        await github.syncNow()
        #expect(repo.scans == 1)
        repo.push()
        await github.syncNow()
        #expect(repo.scans == 2)
        github.stop()
    }

    @Test func aFailedBranchReadStillCountsMainAndTriesAgain() async throws {
        let repo = FakeRepo()
        repo.branchesFail = true
        repo.main = [.init(sha: "a1", title: "feat: main", date: today)]
        repo.branches = [[.init(sha: "b1", title: "feat: branch", date: today)]]
        let (github, game) = try await connected(repo)
        #expect(count(game) == 1)
        #expect(github.lastError?.contains("Org/app") == true)
        repo.branchesFail = false
        await github.syncNow()
        #expect(count(game) == 2)
        #expect(github.lastError == nil)
        github.stop()
    }

    @Test func aNewGameDoesNotPayAgain() async throws {
        let repo = FakeRepo()
        repo.branches = [[.init(sha: "a1", title: "feat: login", date: today)]]
        let (github, game) = try await connected(repo)
        #expect(!game.extras.state.gitHub.commitKeys.isEmpty)
        #expect(game.extras.state.newGame().gitHub.commitKeys == game.extras.state.gitHub.commitKeys)
        github.stop()
    }

    @Test func squashTitlesAndOldKeys() {
        func commit(_ title: String) -> GitHubCommit {
            GitHubCommit(sha: "a", repository: "r", authorName: "", authorEmail: "", message: title, date: Date())
        }
        #expect(commit("Login (#12)\n\nbody").squashedPullRequest == 12)
        #expect(commit("Fix #12").squashedPullRequest == nil)
        #expect(commit("Use f(x)").squashedPullRequest == nil)
        #expect(GitHubCommitProcessor.pruned(["100:a", "300:b"], before: Date(timeIntervalSince1970: 200)) == ["300:b"])
    }
}
