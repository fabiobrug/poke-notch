//
//  GitHubCommitCheckTests.swift
//  PokeNotchTests
//
//  "Why didn't my last commit count?": each reason GitHub's commit search can miss
//  a push, from the JSON GitHub actually returns.
//

import Foundation
import Testing
@testable import PokeNotch

struct GitHubCommitCheckTests {
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private func push(_ repo: String = "acme/app", ref: String = "refs/heads/main", head: String = "abc123") throws -> GitHubPushProbe {
        let json = #"{"type":"PushEvent","created_at":"2026-12-02T12:00:00Z","repo":{"name":"\#(repo)"},"payload":{"ref":"\#(ref)","head":"\#(head)","before":"000"}}"#
        return try decoder.decode(GitHubPushProbe.self, from: Data(json.utf8))
    }

    private func repo(_ name: String = "acme/app", defaultBranch: String = "main", fork: Bool = false) throws -> GitHubRepoInfo {
        let json = #"{"full_name":"\#(name)","default_branch":"\#(defaultBranch)","fork":\#(fork),"private":true}"#
        return try decoder.decode(GitHubRepoInfo.self, from: Data(json.utf8))
    }

    private func commit(email: String = "fabio@work.com", login: String?) throws -> GitHubCommitDetail {
        let author = login.map { #"{"login":"\#($0)","id":1}"# } ?? "null"
        let json = #"{"sha":"abc123","commit":{"author":{"name":"Fabio","email":"\#(email)","date":"2026-12-02T11:59:00Z"}},"author":\#(author)}"#
        return try decoder.decode(GitHubCommitDetail.self, from: Data(json.utf8))
    }

    @Test func nothingPushedOrNotVisible() {
        #expect(GitHubCommitCheck.diagnose(push: nil, repo: nil, commit: nil, inSearch: false, username: "fabio") == .noRecentPush)
    }

    @Test func aRepositoryTheTokenCantOpen() throws {
        #expect(GitHubCommitCheck.diagnose(push: try push(), repo: nil, commit: nil, inSearch: false, username: "fabio")
                == .cantSeeRepo(repo: "acme/app"))
    }

    @Test func aPushToAnotherBranch() throws {
        let check = GitHubCommitCheck.diagnose(push: try push(ref: "refs/heads/feature/login"), repo: try repo(),
                                               commit: nil, inSearch: false, username: "fabio")
        #expect(check == .notDefaultBranch(repo: "acme/app", branch: "feature/login", defaultBranch: "main"))
    }

    @Test func anEmailThatIsNotOnTheAccount() throws {
        // GitHub returns "author": null when the commit's email isn't on any account.
        let check = GitHubCommitCheck.diagnose(push: try push(), repo: try repo(), commit: try commit(login: nil),
                                               inSearch: false, username: "fabio")
        #expect(check == .emailNotLinked(repo: "acme/app", email: "fabio@work.com"))
        #expect(check.message.contains("fabio@work.com"))
    }

    @Test func aCommitOfAnotherAccount() throws {
        let check = GitHubCommitCheck.diagnose(push: try push(), repo: try repo(), commit: try commit(login: "someone"),
                                               inSearch: false, username: "fabio")
        #expect(check == .otherAccount(repo: "acme/app", login: "someone"))
    }

    @Test func aForkIsNotSearched() throws {
        let check = GitHubCommitCheck.diagnose(push: try push(), repo: try repo(fork: true), commit: try commit(login: "fabio"),
                                               inSearch: false, username: "fabio")
        #expect(check == .fork(repo: "acme/app"))
    }

    @Test func rightButNotIndexedYet() throws {
        let check = GitHubCommitCheck.diagnose(push: try push(), repo: try repo(), commit: try commit(login: "Fabio"),
                                               inSearch: false, username: "fabio")
        #expect(check == .notIndexedYet(repo: "acme/app"))
    }

    @Test func itCounts() throws {
        let check = GitHubCommitCheck.diagnose(push: try push(), repo: try repo(), commit: try commit(login: "fabio"),
                                               inSearch: true, username: "fabio")
        #expect(check == .counts(repo: "acme/app"))
        #expect(check.isOK)
    }
}
