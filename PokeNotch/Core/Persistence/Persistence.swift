//
//  Persistence.swift
//  PokeNotch
//
//  Owns the SwiftData schema and ModelContainer. The store is namespaced under the
//  app's Application Support folder. A fresh in-memory container is available for
//  tests and previews so specs never touch the on-disk store.
//
//  The schema is VERSIONED (`PokeNotchSchemaV1` + `PokeNotchMigrationPlan`). To
//  change a @Model: copy the current models into a `PokeNotchSchemaV2`, edit them
//  there, and add a migration stage (lightweight for additive changes). New
//  non-optional attributes need a default value or a custom stage.
//
//  If the on-disk store still can't be opened, it is MOVED aside into
//  `StoreBackups/<timestamp>/` (never deleted) before a fresh store is created, so
//  a save can always be recovered.
//

import Foundation
import SwiftData
import os

/// Version 1: the schema as shipped since the first PokeNotch builds.
nonisolated enum PokeNotchSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [
            OwnedPokemon.self,
            PlayerProgress.self,
            DailyActivity.self,
            ProcessedCommit.self,
            GameSettings.self,
            PendingEncounter.self,
            Expedition.self,
        ]
    }
}

/// Ordered schema history. Append new versions + stages here; never edit old ones.
nonisolated enum PokeNotchMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [PokeNotchSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

nonisolated enum Persistence {
    static var schema: Schema { Schema(versionedSchema: PokeNotchSchemaV1.self) }

    /// ~/Library/Application Support/PokeNotch/PokeNotch.store
    static var storeURL: URL {
        AppPaths.applicationSupport.appendingPathComponent("PokeNotch.store")
    }

    /// Where an unreadable store is moved instead of being deleted (next to the store).
    static func storeBackupsURL(for store: URL = storeURL) -> URL {
        store.deletingLastPathComponent().appendingPathComponent("StoreBackups", isDirectory: true)
    }

    /// Builds a container. `inMemory` is used by tests/previews.
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        if inMemory {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try ModelContainer(for: schema, migrationPlan: PokeNotchMigrationPlan.self, configurations: [config])
        }

        AppPaths.ensureDirectory(AppPaths.applicationSupport)
        return try makeContainer(at: storeURL)
    }

    /// Opens (or creates) the store at `url`, migrating it through the plan. On an
    /// unrecoverable open failure the old files are moved aside, never deleted.
    static func makeContainer(at url: URL) throws -> ModelContainer {
        let config = ModelConfiguration(schema: schema, url: url)
        do {
            return try ModelContainer(for: schema, migrationPlan: PokeNotchMigrationPlan.self, configurations: [config])
        } catch {
            Log.app.error("Store open failed: \(error.localizedDescription, privacy: .public)")
            let moved = moveStoreAside(at: url)
            Log.app.error("Old store moved to \(moved?.path ?? "nowhere", privacy: .public); starting fresh")
            return try ModelContainer(for: schema, migrationPlan: PokeNotchMigrationPlan.self, configurations: [config])
        }
    }

    /// Moves the SQLite store and its sidecar files into a timestamped backup folder.
    /// Returns the folder (nil if there was nothing to move).
    @discardableResult
    static func moveStoreAside(at url: URL = storeURL, now: Date = Date()) -> URL? {
        let fm = FileManager.default
        let files = [url.path, url.path + "-wal", url.path + "-shm"].filter { fm.fileExists(atPath: $0) }
        guard !files.isEmpty else { return nil }
        let folder = storeBackupsURL(for: url).appendingPathComponent(Self.timestamp(now), isDirectory: true)
        AppPaths.ensureDirectory(folder)
        for path in files {
            let target = folder.appendingPathComponent((path as NSString).lastPathComponent)
            do {
                try fm.moveItem(atPath: path, toPath: target.path)
            } catch {
                // Last resort: copy so the original bytes still exist somewhere.
                try? fm.copyItem(atPath: path, toPath: target.path)
                try? fm.removeItem(atPath: path)
            }
        }
        return folder
    }

    static func timestamp(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return fmt.string(from: date)
    }
}
