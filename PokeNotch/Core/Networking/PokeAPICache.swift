//
//  PokeAPICache.swift
//  PokeNotch
//
//  On-disk TTL cache for decoded PokéAPI JSON. Pokémon data changes almost never,
//  so TTLs are long (PokéAPI explicitly asks clients to cache locally). Sprites are
//  cached separately by SpriteCache (no expiry).
//

import Foundation

actor PokeAPICache {
    struct TTL {
        static let pokemon: TimeInterval = 7 * 24 * 3600
        static let species: TimeInterval = 30 * 24 * 3600
        static let evolution: TimeInterval = 30 * 24 * 3600
        static let list: TimeInterval = 7 * 24 * 3600
    }

    private let directory: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(directory: URL = AppPaths.apiCache) {
        self.directory = directory
        AppPaths.ensureDirectory(directory)
    }

    private struct Envelope<T: Codable>: Codable {
        let storedAt: Date
        let value: T
    }

    private func fileURL(for key: String) -> URL {
        // Keys are API paths like "pokemon/25"; flatten to a safe filename.
        let safe = key.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        return directory.appendingPathComponent(safe).appendingPathExtension("json")
    }

    /// Returns a cached value if present and younger than `ttl`. `now` is injectable for tests.
    func value<T: Codable & Sendable>(_ type: T.Type, key: String, ttl: TimeInterval, now: Date = Date()) -> T? {
        let url = fileURL(for: key)
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let envelope = try? decoder.decode(Envelope<T>.self, from: data) else { return nil }
        guard now.timeIntervalSince(envelope.storedAt) <= ttl else { return nil }
        return envelope.value
    }

    func store<T: Codable & Sendable>(_ value: T, key: String, now: Date = Date()) {
        let url = fileURL(for: key)
        let envelope = Envelope(storedAt: now, value: value)
        guard let data = try? encoder.encode(envelope) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// Removes all cached JSON. Returns bytes freed (best effort).
    @discardableResult
    func clear() -> Int {
        let fm = FileManager.default
        var freed = 0
        if let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey]) {
            for item in items {
                let size = (try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                if (try? fm.removeItem(at: item)) != nil { freed += size }
            }
        }
        return freed
    }
}
