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

    init(transport: PokeAPITransport = NetworkClient()) {
        self.transport = transport
        AppPaths.ensureDirectory(AppPaths.spritesNormal)
        AppPaths.ensureDirectory(AppPaths.spritesShiny)
    }

    /// Returns a local file path for the sprite, downloading it once if needed.
    /// Returns nil if there is no remote URL or the download fails (caller shows a placeholder).
    func localSpritePath(pokemonID: Int, remoteURL: String?, shiny: Bool) async -> String? {
        let destination = fileURL(pokemonID: pokemonID, shiny: shiny)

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
                Log.cache.debug("cached sprite \(pokemonID) shiny=\(shiny)")
                return destination.path
            } catch {
                Log.cache.error("sprite download failed for \(pokemonID): \(error.localizedDescription, privacy: .public)")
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
        fileManager.fileExists(atPath: fileURL(pokemonID: pokemonID, shiny: shiny).path)
    }

    /// Removes all cached sprites. Returns bytes freed (best effort).
    @discardableResult
    func clear() -> Int {
        var freed = 0
        for dir in [AppPaths.spritesNormal, AppPaths.spritesShiny] {
            if let items = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey]) {
                for item in items {
                    let size = (try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    if (try? fileManager.removeItem(at: item)) != nil { freed += size }
                }
            }
        }
        return freed
    }

    private func fileURL(pokemonID: Int, shiny: Bool) -> URL {
        let dir = shiny ? AppPaths.spritesShiny : AppPaths.spritesNormal
        return dir.appendingPathComponent("\(pokemonID).png")
    }
}
