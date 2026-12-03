//
//  SpriteCache.swift
//  PokeNotch
//
//  Downloads and caches pixel-art sprites once, under
//  ~/Library/Application Support/PokeNotch/Sprites/{normal,shiny}/{id}.png.
//  No automatic expiry — sprites don't change. Never re-downloads a cached file.
//

import Foundation
import os

actor SpriteCache {
    private let transport: PokeAPITransport
    private let fileManager = FileManager.default
    /// In-flight downloads coalesced by destination path so concurrent callers
    /// for the same sprite share one network request.
    private var inFlight: [String: Task<String?, Never>] = [:]

    private let normal: URL
    private let shiny: URL

    /// `root`: where sprites go (tests use a temp folder).
    init(transport: PokeAPITransport = NetworkClient(), root: URL = AppPaths.sprites) {
        self.transport = transport
        normal = root.appendingPathComponent("normal", isDirectory: true)
        shiny = root.appendingPathComponent("shiny", isDirectory: true)
        AppPaths.ensureDirectory(normal)
        AppPaths.ensureDirectory(shiny)
    }

    /// Returns a local file path for the sprite, downloading it once if needed.
    /// Returns nil if there is no remote URL or the download fails (caller shows a placeholder).
    func localSpritePath(pokemonID: Int, remoteURL: String?, shiny: Bool) async -> String? {
        await localSpritePath(name: String(pokemonID), remoteURL: remoteURL, shiny: shiny)
    }

    /// The same for a form that shares its species' id ("493-fire").
    func localSpritePath(name: String, remoteURL: String?, shiny: Bool) async -> String? {
        let destination = fileURL(name: name, shiny: shiny)

        if fileManager.fileExists(atPath: destination.path) {
            return destination.path
        }
        guard let remoteURL, let url = URL(string: remoteURL) else {
            return nil
        }

        let key = destination.path
        if let existing = inFlight[key] {
            return await existing.value
        }

        let task = Task<String?, Never> { [transport] in
            do {
                let data = try await transport.data(from: url)
                guard !data.isEmpty else { return nil }
                try data.write(to: destination, options: .atomic)
                Log.cache.debug("cached sprite \(name, privacy: .public) shiny=\(shiny)")
                return destination.path
            } catch {
                Log.cache.error("sprite download failed for \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }

    /// Whether a sprite is already on disk.
    func isCached(pokemonID: Int, shiny: Bool) -> Bool {
        fileManager.fileExists(atPath: fileURL(name: String(pokemonID), shiny: shiny).path)
    }

    /// Removes all cached sprites. Returns bytes freed (best effort).
    @discardableResult
    func clear() -> Int {
        var freed = 0
        for dir in [normal, shiny] {
            if let items = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey]) {
                for item in items {
                    let size = (try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    if (try? fileManager.removeItem(at: item)) != nil { freed += size }
                }
            }
        }
        return freed
    }

    private func fileURL(name: String, shiny isShiny: Bool) -> URL {
        let dir = isShiny ? shiny : normal
        return dir.appendingPathComponent("\(name).png")
    }
}
