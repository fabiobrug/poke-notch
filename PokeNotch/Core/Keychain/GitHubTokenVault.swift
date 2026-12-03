//
//  GitHubTokenVault.swift
//  PokeNotch
//
//  The one place that reads the GitHub token. It is read from the Keychain once
//  and kept in memory, so macOS asks for access at most once per launch. A token
//  macOS won't hand over ("blocked") is never mistaken for a token that isn't there.
//

import Foundation

/// What came back from asking for a secret.
nonisolated enum SecretRead: Equatable, Sendable {
    case found(String)
    /// There is nothing saved.
    case missing
    /// It is saved, but macOS didn't let this copy of the app read it.
    case blocked(Int32)
}

/// Where secrets are kept (the Keychain; in memory in tests).
nonisolated protocol SecretStore: Sendable {
    func read(_ key: KeychainService.Key) -> SecretRead
    /// Whether it is saved, without reading it (never asks the user anything).
    func exists(_ key: KeychainService.Key) -> Bool
    @discardableResult func set(_ value: String?, for key: KeychainService.Key) -> Bool
    @discardableResult func delete(_ key: KeychainService.Key) -> Bool
}

/// A store that lives only in memory: tests never reach the user's real token.
nonisolated final class MemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    func read(_ key: KeychainService.Key) -> SecretRead {
        lock.withLock { values[key.rawValue].map { .found($0) } ?? .missing }
    }

    func exists(_ key: KeychainService.Key) -> Bool {
        lock.withLock { values[key.rawValue] != nil }
    }

    func set(_ value: String?, for key: KeychainService.Key) -> Bool {
        lock.withLock { values[key.rawValue] = value }
        return true
    }

    func delete(_ key: KeychainService.Key) -> Bool {
        lock.withLock { values[key.rawValue] = nil }
        return true
    }
}

@MainActor
final class GitHubTokenVault {
    static let shared = GitHubTokenVault(
        store: AppRuntime.isRunningTests ? MemorySecretStore() : KeychainService())

    private let store: SecretStore
    private var cached: SecretRead?
    private var reading: Task<SecretRead, Never>?

    init(store: SecretStore) {
        self.store = store
    }

    var exists: Bool { store.exists(.githubToken) }

    /// The token, read at most once. A blocked read is remembered too, so nothing in
    /// the background asks the user again; `retry` (a click) does.
    func load(retry: Bool = false) async -> SecretRead {
        if let reading { return await reading.value }
        if let cached {
            if case .blocked = cached, retry {} else if cached != .missing { return cached }
        }
        let store = store
        // Off the main thread: the read waits while macOS asks the user.
        let task = Task.detached { store.read(.githubToken) }
        reading = task
        let result = await task.value
        // A token saved or removed while waiting wins over what was read.
        if reading == task {
            reading = nil
            cached = result
            return result
        }
        return cached ?? .missing
    }

    /// Saves a token that is known to work. False when macOS refused to save it
    /// (it still works until the app quits).
    @discardableResult
    func save(_ token: String) -> Bool {
        reading = nil
        cached = .found(token)
        return store.set(token, for: .githubToken)
    }

    func remove() {
        reading = nil
        cached = .missing
        store.delete(.githubToken)
    }
}
