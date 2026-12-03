//
//  GitHubService.swift
//  PokeNotch
//
//  Grants XP for the user's commits. Each commit is processed exactly once (SHA
//  dedup via ProcessedCommit). The token lives only in the Keychain. Polls every
//  10 minutes; a manual "Sync Now" is also exposed.
//

import Combine
import Foundation
import SwiftData
import os

@MainActor
final class GitHubService: ObservableObject {
    private let vault: GitHubTokenVault
    private let transport: GitHubTransport
    private let client: GitHubClient
    private let game: GameStore
    private var pollTimer: Timer?

    static let pollInterval: TimeInterval = 600 // 10 minutes

    @Published private(set) var isConnected = false
    /// The token is saved, but macOS didn't let this copy of the app read it.
    @Published private(set) var isTokenBlocked = false
    /// Reading the saved token (macOS may be asking the user right now).
    @Published private(set) var isUnlocking = false
    /// What the token can see (private and organization repositories).
    @Published private(set) var tokenAccess: GitHubTokenAccess = .unknown
    @Published private(set) var username = ""
    @Published private(set) var avatarURL = ""
    @Published private(set) var isSyncing = false
    @Published private(set) var lastSyncAt: Date?
    @Published private(set) var lastError: String?
    /// The answer to "why didn't my last commit count?" (nil until asked).
    @Published private(set) var commitCheck: GitHubCommitCheck?
    @Published private(set) var isCheckingCommit = false

    init(game: GameStore, vault: GitHubTokenVault = .shared, transport: GitHubTransport = NetworkClient()) {
        self.game = game
        self.vault = vault
        self.transport = transport
        client = GitHubClient(transport: transport)
        let settings = game.xp.gameSettings()
        username = settings.githubUsername
        avatarURL = settings.githubAvatarURL
    }

    func start() {
        guard vault.exists else { return }
        Task { await unlock() }
    }

    /// Reads the saved token and goes back to counting. `retry` asks macOS again after
    /// it said no (the Try Again button).
    func unlock(retry: Bool = false) async {
        guard !isConnected, !isUnlocking else { return }
        isUnlocking = true
        let read = await vault.load(retry: retry)
        isUnlocking = false
        guard !isConnected else { return } // a new token was connected meanwhile
        switch read {
        case .found(let token):
            isTokenBlocked = false
            await client.setToken(token)
            if username.isEmpty, await !refreshAccount() {
                startPolling() // no internet yet: the next poll tries again
                return
            }
            isConnected = true
            lastError = nil
            startPolling()
            await syncNow()
            if tokenAccess == .unknown { await refreshAccount() }
        case .blocked(let status):
            isTokenBlocked = true
            Log.github.error("macOS didn't allow reading the token (\(status, privacy: .public))")
        case .missing:
            isTokenBlocked = false
        }
    }

    /// Asks GitHub whose token this is and what it can see.
    @discardableResult
    private func refreshAccount() async -> Bool {
        do {
            let account = try await client.account()
            tokenAccess = account.access
            remember(account.user)
            return true
        } catch {
            lastError = message(for: error)
            return false
        }
    }

    private func remember(_ user: GitHubUser) {
        let settings = game.xp.gameSettings()
        settings.githubUsername = user.login
        settings.githubAvatarURL = user.avatarURL ?? ""
        settings.githubTrackingEnabled = true
        try? game.context.save()
        username = user.login
        avatarURL = user.avatarURL ?? ""
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    /// Connects using a Personal Access Token entered by the user in the app. GitHub has
    /// to accept it first: a bad token, or no internet, never costs the one already saved.
    func connect(token: String) async {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            let account = try await GitHubClient(transport: transport, token: trimmed).account()
            let saved = vault.save(trimmed)
            await client.setToken(trimmed)
            tokenAccess = account.access
            remember(account.user)
            isConnected = true
            isTokenBlocked = false
            startPolling()
            await syncNow()
            if !saved {
                lastError = "Connected, but macOS didn't save the token in the Keychain. You'll have to paste it again next time you open PokeNotch."
            }
            Log.github.info("connected as \(account.user.login, privacy: .public)")
        } catch {
            lastError = message(for: error)
            Log.github.error("connect failed: \(self.lastError ?? "", privacy: .public)")
        }
    }

    func disconnect() {
        stop()
        vault.remove()
        Task { await client.setToken(nil) }
        let settings = game.xp.gameSettings()
        settings.githubUsername = ""
        settings.githubAvatarURL = ""
        settings.githubTrackingEnabled = false
        try? game.context.save()
        username = ""
        avatarURL = ""
        isConnected = false
        isTokenBlocked = false
        tokenAccess = .unknown
        lastError = nil
    }

    /// Fetches the user's commits via search and awards XP for any not seen before
    /// (idempotent, deduped by SHA). Bounded to commits on/after the baseline day so
    /// connecting never back-fills years of history in one flood.
    func syncNow() async {
        guard isConnected, !username.isEmpty else { return }
        isSyncing = true
        defer { isSyncing = false }

        do {
            let sinceDay = Self.baselineSinceDay()
            var commits: [GitHubCommit] = []
            var page = 1
            while page <= Self.maxSearchPages {
                let result = try await client.searchCommits(author: username, sinceDay: sinceDay, page: page)
                commits += GitHubCommitProcessor.commits(fromSearch: result.items)
                if result.items.count < Self.searchPageSize { break }
                page += 1
            }

            let processed = existingProcessedSHAs()
            let awardable = GitHubCommitProcessor.newAwardable(commits: commits, processedSHAs: processed)

            for commit in awardable {
                game.context.insert(ProcessedCommit(
                    sha: commit.sha,
                    repository: commit.repository,
                    author: commit.authorName,
                    committedAt: commit.date
                ))
                game.awardCommitXP(metadata: commit.sha)
            }
            try? game.context.save()
            if let newest = awardable.max(by: { $0.date < $1.date }) {
                game.noteCommitRepository(newest.repository)
            }
            await syncRepositoryLanguages(Set(commits.map(\.repository)))
            await syncActivity(sinceDay: sinceDay)
            lastSyncAt = Date()
            lastError = nil
            if !awardable.isEmpty {
                Log.github.info("awarded \(awardable.count) new commit(s)")
            }
        } catch {
            lastError = message(for: error)
            Log.github.error("sync failed: \(self.lastError ?? "", privacy: .public)")
        }
    }

    /// Looks at the latest push on GitHub and says why it does or doesn't count:
    /// pushed? default branch? email on the account? repository visible to the token?
    /// indexed by search yet? Read-only; awards nothing.
    func checkLastCommit() async {
        guard isConnected, !username.isEmpty else { return }
        isCheckingCommit = true
        defer { isCheckingCommit = false }
        do {
            let pushes = try await client.recentPushes(username: username)
            guard let push = pushes.first, let repoName = push.repo?.name else {
                commitCheck = .noRecentPush
                return
            }
            let repo = try? await client.repoInfo(fullName: repoName)
            var commit: GitHubCommitDetail?
            var inSearch = false
            if repo != nil, let sha = push.payload?.head {
                commit = try? await client.commitDetail(repo: repoName, sha: sha)
                inSearch = (try? await client.searchHasCommit(author: username, sha: sha)) ?? false
            }
            commitCheck = GitHubCommitCheck.diagnose(push: push, repo: repo, commit: commit,
                                                     inSearch: inSearch, username: username)
            Log.github.info("commit check: \(String(describing: self.commitCheck), privacy: .public)")
        } catch {
            commitCheck = .failed(message(for: error))
        }
    }

    /// Merged PRs, reviews and closed issues since the baseline (deduped by item id).
    private func syncActivity(sinceDay: String) async {
        for kind in GitHubActivityKind.allCases {
            var seen = Set<Int>()
            for query in kind.queries(username: username, sinceDay: sinceDay) {
                guard let result = try? await client.searchIssues(query: query) else { continue }
                for item in result.items where seen.insert(item.id).inserted {
                    game.awardGitHubActivity(kind, itemID: item.id, repository: item.repository)
                }
            }
        }
    }

    /// Looks up the primary language of repos we haven't seen yet (a few per sync).
    private func syncRepositoryLanguages(_ repos: Set<String>) async {
        let unknown = repos.filter { game.extras.state.gitHub.repoLanguages[$0] == nil }.sorted().prefix(6)
        for repo in unknown {
            let language = (try? await client.repository(fullName: repo))?.language ?? ""
            game.extras.update { $0.gitHub.repoLanguages[repo] = language }
        }
    }

    static let searchPageSize = 100
    static let maxSearchPages = 3
    /// Trailing window (in days) of commits counted. A moving lower bound rather than
    /// a fixed one: dedup by SHA means each commit is awarded exactly once, and the
    /// full history is never dumped in a single flood. Includes private repos the
    /// token can read.
    static let baselineLookbackDays = 7

    /// Lower bound (YYYY-MM-DD) for counted commits: start of the day
    /// `baselineLookbackDays` ago.
    static func baselineSinceDay(now: Date = Date()) -> String {
        let cal = Calendar.current
        let start = cal.startOfDay(for: cal.date(byAdding: .day, value: -baselineLookbackDays, to: now) ?? now)
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: start)
    }

    /// Lifetime PRs merged / reviews / issues closed (for the settings UI).
    var activityTotals: (prs: Int, reviews: Int, issues: Int) {
        let state = game.extras.state.gitHub
        return (state.prsMerged, state.reviews, state.issuesClosed)
    }

    /// Commits recorded today and their XP (for the settings UI).
    var commitsToday: Int {
        game.todayActivitySnapshot()?.commitCount ?? 0
    }

    var xpFromCommitsToday: Int {
        commitsToday * game.xp.gameSettings().xpPerCommit
    }

    private func existingProcessedSHAs() -> Set<String> {
        let all = (try? game.context.fetch(FetchDescriptor<ProcessedCommit>())) ?? []
        return Set(all.map(\.sha))
    }

    private func startPolling() {
        pollTimer?.invalidate()
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { self.isConnected ? await self.syncNow() : await self.unlock() }
            }
        }
        pollTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func message(for error: Error) -> String {
        if let netError = error as? NetworkError {
            if case .http(let status) = netError {
                if status == 401 { return "Invalid or expired token." }
                if status == 403 { return "Rate limited or insufficient scope." }
                if status == 404 { return "User not found." }
            }
            return netError.errorDescription ?? "Network error"
        }
        return error.localizedDescription
    }
}
