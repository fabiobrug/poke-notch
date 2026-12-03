//
//  KeychainService.swift
//  PokeNotch
//
//  Stores secrets (the GitHub token) in the macOS Keychain. Never UserDefaults,
//  never SwiftData, never plaintext files.
//

import Foundation
import Security

nonisolated struct KeychainService: SecretStore {
    let service: String

    init(service: String = "com.basehit.PokeNotch") {
        self.service = service
    }

    enum Key: String {
        case githubToken = "github.token"
    }

    /// Replaces the saved value. The old entry is removed instead of updated: its list of
    /// allowed app copies belongs to older builds, and a new entry belongs to this one.
    @discardableResult
    func set(_ value: String?, for key: Key) -> Bool {
        guard let value, !value.isEmpty else { return delete(key) }
        guard delete(key) else { return false }
        let insert: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        return SecItemAdd(insert as CFDictionary, nil) == errSecSuccess
    }

    /// Reads a secret, telling "not saved" apart from "macOS didn't allow it".
    func read(_ key: Key) -> SecretRead {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return Self.outcome(status: status, data: result as? Data)
    }

    static func outcome(status: OSStatus, data: Data?) -> SecretRead {
        if status == errSecItemNotFound { return .missing }
        guard status == errSecSuccess else { return .blocked(status) }
        guard let data, let value = String(data: data, encoding: .utf8), !value.isEmpty else { return .missing }
        return .found(value)
    }

    /// Looks only at the entry's attributes, so macOS never asks for anything.
    func exists(_ key: Key) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    func delete(_ key: Key) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
