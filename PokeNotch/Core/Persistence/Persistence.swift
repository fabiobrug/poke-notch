//
//  Persistence.swift
//  PokeNotch
//
//  Owns the SwiftData schema and ModelContainer. The store is namespaced under the
//  app's Application Support folder. A fresh in-memory container is available for
//  tests and previews so specs never touch the on-disk store.
//
//  Pre-1.0: if the on-disk store can't be opened (an incompatible schema change),
//  it is recreated rather than failing to launch. Proper versioned migrations come
//  before release.
//

import Foundation
import SwiftData
import os

nonisolated enum Persistence {
    static var schema: Schema {
        Schema([
            OwnedPokemon.self,
            PlayerProgress.self,
            DailyActivity.self,
            ProcessedCommit.self,
            GameSettings.self,
            PendingEncounter.self,
            Expedition.self,
        ])
    }

    /// ~/Library/Application Support/PokeNotch/PokeNotch.store
    static var storeURL: URL {
        AppPaths.applicationSupport.appendingPathComponent("PokeNotch.store")
    }

    /// Builds a container. `inMemory` is used by tests/previews.
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        if inMemory {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try ModelContainer(for: schema, configurations: [config])
        }

        AppPaths.ensureDirectory(AppPaths.applicationSupport)
        let config = ModelConfiguration(schema: schema, url: storeURL)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            Log.app.error("Store open failed, recreating: \(error.localizedDescription, privacy: .public)")
            deleteStore()
            return try ModelContainer(for: schema, configurations: [config])
        }
    }

    /// Removes the SQLite store and its sidecar files.
    static func deleteStore() {
        let base = storeURL.path
        for path in [base, base + "-wal", base + "-shm"] {
            try? FileManager.default.removeItem(atPath: path)
        }
    }
}
