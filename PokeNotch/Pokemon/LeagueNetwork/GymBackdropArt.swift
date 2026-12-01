//
//  GymBackdropArt.swift
//  PokeNotch
//
//  Pixel-art scenery for your gym (beach, city, caves, forest, volcano…): Pokémon
//  Showdown's battle backgrounds, downloaded once into Sprites/backdrops/ — the
//  same source as the trainer sprites.
//

import AppKit
import SwiftUI
import os

nonisolated enum GymBackdropArt {
    static let remoteBase = "https://play.pokemonshowdown.com/fx/"

    static var directory: URL { AppPaths.sprites.appendingPathComponent("backdrops", isDirectory: true) }

    /// Only plain ids ("bg-beach") ever become file names / URLs.
    static func isValidID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 40 && id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
    }

    static func path(_ id: String) -> String { directory.appendingPathComponent("\(id).png").path }

    /// The image if it's already on disk (cheap; safe in a view body).
    static func cachedPath(_ id: String) -> String? {
        guard isValidID(id) else { return nil }
        let p = path(id)
        return FileManager.default.fileExists(atPath: p) ? p : nil
    }

    /// Downloads it once; nil offline.
    static func ensure(_ id: String) async -> String? {
        guard isValidID(id) else { return nil }
        if let cached = cachedPath(id) { return cached }
        guard let url = URL(string: remoteBase + "\(id).png"),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              NSImage(data: data) != nil else { return nil }
        AppPaths.ensureDirectory(directory)
        do {
            try data.write(to: URL(fileURLWithPath: path(id)), options: .atomic)
            return path(id)
        } catch {
            Log.cache.error("gym backdrop \(id, privacy: .public) save failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

/// Decoded backdrops, kept in memory (a handful of ~750×500 images).
@MainActor
enum GymBackdropImages {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(at path: String) -> NSImage? {
        if let hit = cache.object(forKey: path as NSString) { return hit }
        guard let image = NSImage(contentsOfFile: path) else { return nil }
        cache.setObject(image, forKey: path as NSString)
        return image
    }
}
