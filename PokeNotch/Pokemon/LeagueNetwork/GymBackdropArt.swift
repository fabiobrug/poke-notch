//
//  GymBackdropArt.swift
//  PokeNotch
//
//  Scenery for your rooms: pixel-art places for your gym (beach, city, caves,
//  volcano…) and the 3DS games' League interiors for the Elite Four and the
//  Champion (the Elite Four arena, a library, Wallace's gym, Sky Pillar…). All of
//  it is Pokémon Showdown's battle backgrounds, downloaded once into
//  Sprites/backdrops/ — the same source as the trainer sprites.
//

import AppKit
import SwiftUI
import os

nonisolated enum GymBackdropArt {
    static let remoteBase = "https://play.pokemonshowdown.com/"

    static var directory: URL { AppPaths.sprites.appendingPathComponent("backdrops", isDirectory: true) }

    /// Only Showdown background paths ("fx/bg-beach.png", "sprites/gen6bgs/bg-library.jpg")
    /// ever become URLs / file names.
    static func isValidArt(_ art: String) -> Bool {
        (art.hasPrefix("fx/bg-") || art.hasPrefix("sprites/gen6bgs/bg-"))
            && (art.hasSuffix(".png") || art.hasSuffix(".jpg"))
            && !art.contains("..") && art.count <= 60
            && art.allSatisfy { $0.isLetter || $0.isNumber || "-/.".contains($0) }
    }

    /// "fx/bg-beach.png" → "bg-beach.png" (the file kept in Sprites/backdrops/).
    static func fileName(_ art: String) -> String { String(art.split(separator: "/").last ?? "") }

    static func path(_ art: String) -> String { directory.appendingPathComponent(fileName(art)).path }

    /// The image if it's already on disk (cheap; safe in a view body).
    static func cachedPath(_ art: String) -> String? {
        guard isValidArt(art) else { return nil }
        let p = path(art)
        return FileManager.default.fileExists(atPath: p) ? p : nil
    }

    /// Downloads it once; nil offline.
    static func ensure(_ art: String) async -> String? {
        guard isValidArt(art) else { return nil }
        if let cached = cachedPath(art) { return cached }
        guard let url = URL(string: remoteBase + art),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              NSImage(data: data) != nil else { return nil }
        AppPaths.ensureDirectory(directory)
        do {
            try data.write(to: URL(fileURLWithPath: path(art)), options: .atomic)
            return path(art)
        } catch {
            Log.cache.error("backdrop \(art, privacy: .public) save failed: \(error.localizedDescription, privacy: .public)")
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
