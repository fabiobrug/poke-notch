//
//  AppPaths.swift
//  PokeNotch
//
//  Resolves the app's local storage locations under Application Support.
//  Everything PokeNotch stores lives locally under ~/Library/Application Support/PokeNotch/.
//

import Foundation
import os

nonisolated enum AppPaths {
    static let appFolderName = "PokeNotch"

    /// ~/Library/Application Support/PokeNotch/
    static var applicationSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent(appFolderName, isDirectory: true)
    }

    static var sprites: URL { applicationSupport.appendingPathComponent("Sprites", isDirectory: true) }
    static var spritesNormal: URL { sprites.appendingPathComponent("normal", isDirectory: true) }
    static var spritesShiny: URL { sprites.appendingPathComponent("shiny", isDirectory: true) }
    static var apiCache: URL { applicationSupport.appendingPathComponent("APICache", isDirectory: true) }

    /// Creates a directory (and intermediates) if missing. Best-effort.
    @discardableResult
    static func ensureDirectory(_ url: URL) -> Bool {
        if FileManager.default.fileExists(atPath: url.path) { return true }
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return true
        } catch {
            Log.cache.error("Failed to create directory \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
