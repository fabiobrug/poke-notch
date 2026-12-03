//
//  GitHubTokenTests.swift
//  PokeNotchTests
//
//  The saved token is never lost or mistaken for a missing one.
//

import Foundation
import Security
import SwiftData
import Testing
@testable import PokeNotch

/// A store whose read can be blocked, like the Keychain after a rebuild.
private nonisolated final class FakeStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: String?
    private var blocked: Bool
    private var readCount = 0
    private let savingWorks: Bool

    init(_ value: String? = nil, blocked: Bool = false, savingWorks: Bool = true) {
        self.value = value
        self.blocked = blocked
        self.savingWorks = savingWorks
    }

    var reads: Int { lock.withLock { readCount } }
    var current: String? { lock.withLock { value } }
    func allow() { lock.withLock { blocked = false } }

    func read(_ key: KeychainService.Key) -> SecretRead {
        lock.withLock {
            readCount += 1
            if blocked { return .blocked(errSecAuthFailed) }
            return value.map { .found($0) } ?? .missing
        }
    }
    func exists(_ key: KeychainService.Key) -> Bool { lock.withLock { value != nil } }
    func set(_ value: String?, for key: KeychainService.Key) -> Bool {
        guard savingWorks else { return false }
        lock.withLock { self.value = value }
        return true
    }
    func delete(_ key: KeychainService.Key) -> Bool {
        lock.withLock { value = nil }
        return true
    }
}

/// A GitHub that accepts (or refuses) the token and has one commit in an organization.
private nonisolated struct FakeGitHub: GitHubTransport {
    var failure: NetworkError?
    var scopes: String? = "repo"

    func data(for request: URLRequest) async throws -> Data { try await response(for: request).0 }

    func response(for request: URLRequest) async throws -> (Data, [String: String]) {
        if let failure { throw failure }
        let path = request.url?.path ?? ""
        let json: String
        if path == "/user" {
            json = #"{"login":"kizz","id":1,"avatar_url":"https://example.com/a.png"}"#
        } else if path == "/search/commits" {
            json = """
            {"total_count":1,"items":[{"sha":"org1","commit":{"message":"feat: x","author":{"name":"Kizz",\
            "email":"k@x.com","date":"2026-12-03T10:00:00.000-03:00"}},"repository":{"full_name":"Org/private"}}]}
            """
        } else if path == "/graphql" {
            json = #"{"data":{"viewer":{"id":"U_1"}}}"#
        } else if path == "/user/repos" {
            json = "[]"
        } else if path.hasPrefix("/search/") {
            json = #"{"total_count":0,"items":[]}"#
        } else {
            json = #"{"full_name":"Org/private","language":"Swift","default_branch":"main"}"#
        }
        return (Data(json.utf8), scopes.map { ["x-oauth-scopes": $0] } ?? [:])
    }
}

@MainActor
struct GitHubTokenTests {
    private func service(_ store: FakeStore, _ gitHub: FakeGitHub = FakeGitHub(),
                         username: String = "kizz") throws -> (GitHubService, GameStore) {
        let (game, _) = try makeStore()
        game.xp.gameSettings().githubUsername = username
        return (GitHubService(game: game, vault: GitHubTokenVault(store: store), transport: gitHub), game)
    }

    @Test func aRefusedReadIsNotAMissingToken() {
        #expect(KeychainService.outcome(status: errSecItemNotFound, data: nil) == .missing)
        #expect(KeychainService.outcome(status: errSecAuthFailed, data: nil) == .blocked(errSecAuthFailed))
        #expect(KeychainService.outcome(status: errSecUserCanceled, data: nil) == .blocked(errSecUserCanceled))
        #expect(KeychainService.outcome(status: errSecSuccess, data: Data("t".utf8)) == .found("t"))
    }

    @Test func aSavedTokenCountsCommitsOnLaunch() async throws {
        let (github, game) = try service(FakeStore("ghp_a"))
        await github.unlock()
        #expect(github.isConnected)
        #expect(github.lastError == nil)
        #expect(game.xp.playerProgress().lifetimeCommits == 1)
        await github.syncNow()
        #expect(game.xp.playerProgress().lifetimeCommits == 1)
        github.stop()
    }

    @Test func aBlockedTokenIsKeptAndComesBackOnRetry() async throws {
        let store = FakeStore("ghp_a", blocked: true)
        let (github, game) = try service(store)
        await github.unlock()
        #expect(!github.isConnected)
        #expect(github.isTokenBlocked)
        #expect(store.current == "ghp_a")
        // Nothing in the background asks macOS again.
        await github.unlock()
        #expect(store.reads == 1)
        store.allow()
        await github.unlock(retry: true)
        #expect(github.isConnected)
        #expect(!github.isTokenBlocked)
        #expect(game.xp.playerProgress().lifetimeCommits == 1)
        github.stop()
    }

    @Test func aFailedConnectKeepsTheSavedToken() async throws {
        for failure in [NetworkError.http(status: 401), .transport("offline")] {
            let store = FakeStore("ghp_good")
            let (github, _) = try service(store, FakeGitHub(failure: failure))
            await github.connect(token: "ghp_bad")
            #expect(store.current == "ghp_good")
            #expect(github.lastError != nil)
        }
    }

    @Test func aTokenMacOSCannotSaveStillWorksAndSaysSo() async throws {
        let (github, _) = try service(FakeStore(savingWorks: false))
        await github.connect(token: "ghp_a")
        #expect(github.isConnected)
        #expect(github.lastError?.contains("Keychain") == true)
        github.stop()
    }

    @Test func aTokenWithoutAUsernameFindsItsAccount() async throws {
        let (github, _) = try service(FakeStore("ghp_a"), username: "")
        await github.unlock()
        #expect(github.isConnected)
        #expect(github.username == "kizz")
        github.stop()
    }

    @Test func disconnectRemovesTheToken() async throws {
        let store = FakeStore("ghp_a")
        let (github, _) = try service(store)
        await github.unlock()
        github.disconnect()
        #expect(store.current == nil)
        #expect(!github.isConnected)
    }

    @Test func tokensThatCannotSeeOrganizationsAreFlagged() async throws {
        #expect(GitHubTokenAccess.evaluate(token: "ghp_a", scopes: "gist, repo") == .full)
        #expect(GitHubTokenAccess.evaluate(token: "ghp_a", scopes: "public_repo") == .noPrivateRepositories)
        #expect(GitHubTokenAccess.evaluate(token: "ghp_a", scopes: "") == .noPrivateRepositories)
        #expect(GitHubTokenAccess.evaluate(token: "github_pat_a", scopes: nil) == .oneOwnerOnly)
        #expect(GitHubTokenAccess.evaluate(token: "ghp_a", scopes: nil) == .unknown)
        let (github, _) = try service(FakeStore(), FakeGitHub(scopes: "public_repo"))
        await github.connect(token: "ghp_a")
        #expect(github.tokenAccess.warning != nil)
        github.stop()
    }
}
