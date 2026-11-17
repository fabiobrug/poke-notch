//
//  SaveSafetyTests.swift
//  PokeNotchTests
//
//  Save export/import round-trip, store recovery (moved aside, never deleted),
//  sprite path re-rooting, and the Sparkle feed guard.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

@MainActor
struct SaveSafetyTests {
    @Test func exportImportRoundTripRestoresEverything() throws {
        let (store, context) = try makeStore()
        let mon = addMon(context, level: 42, speciesID: 6)
        store.setActive(mon)
        mon.prestige = 2
        mon.favorite = true
        let progress = store.xp.playerProgress()
        progress.totalXP = 9_999
        progress.lifetimeCommits = 77
        store.extras.update { $0.candy = 123; $0.badges = ["kanto-brock"]; $0.mega.hasRing = true }
        try context.save()

        let data = try store.makeSaveArchive().encoded()
        let archive = try SaveArchive.decode(data)

        // Import into a completely different, fresh game.
        let (other, otherContext) = try makeStore()
        addMon(otherContext, level: 3, speciesID: 25)
        other.importSave(archive)

        let owned = other.allOwned()
        #expect(owned.count == 1)
        #expect(owned.first?.speciesID == 6)
        #expect(owned.first?.level == 42)
        #expect(owned.first?.prestige == 2)
        #expect(owned.first?.favorite == true)
        #expect(owned.first?.inTeam == true)
        #expect(other.activePokemon()?.uuid == mon.uuid)
        #expect(other.xp.playerProgress().totalXP == 9_999)
        #expect(other.xp.playerProgress().lifetimeCommits == 77)
        #expect(other.extras.state.candy == 123)
        #expect(other.extras.state.badges == ["kanto-brock"])
        #expect(other.extras.state.mega.hasRing)
    }

    @Test func rejectsFilesThatAreNotSaves() {
        #expect(throws: SaveArchive.ArchiveError.self) { try SaveArchive.decode(Data("{}".utf8)) }
        #expect(throws: SaveArchive.ArchiveError.self) { try SaveArchive.decode(Data("not json".utf8)) }
    }

    @Test func spritePathsAreRerootedOnThisMac() {
        let root = URL(fileURLWithPath: "/Users/me/Library/Application Support/PokeNotch/Sprites")
        let moved = SaveArchive.rerootSpritePath("/Users/old/Library/Application Support/PokeNotch/Sprites/normal/6.png",
                                                 spritesRoot: root)
        #expect(moved == "/Users/me/Library/Application Support/PokeNotch/Sprites/normal/6.png")
        #expect(SaveArchive.rerootSpritePath(nil, spritesRoot: root) == nil)
    }

    @Test func unreadableStoreIsMovedAsideNotDeleted() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pn-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("PokeNotch.store")
        try Data("garbage".utf8).write(to: url)
        let folder = try #require(Persistence.moveStoreAside(at: url))
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(folder.path.hasPrefix(dir.path)) // never the real Application Support
        #expect(!FileManager.default.fileExists(atPath: url.path))
        let kept = try Data(contentsOf: folder.appendingPathComponent("PokeNotch.store"))
        #expect(String(decoding: kept, as: UTF8.self) == "garbage")
    }

    @Test func oldExtrasFilesStillDecode() throws {
        // A save written before the new features existed keeps all its data.
        let json = #"{"candy": 7, "badges": ["kanto-brock"], "raidsWon": 3}"#
        let state = try JSONDecoder().decode(GameExtrasState.self, from: Data(json.utf8))
        #expect(state.candy == 7)
        #expect(state.raidsWon == 3)
        #expect(state.nursery.eggs.isEmpty)
        #expect(state.mega.gauge == 0)
        #expect(state.tower.streak == 0)
    }

    @Test func updaterNeedsPokeNotchsOwnFeed() {
        #expect(!UpdaterController.isConfigured(info: [:]))
        #expect(!UpdaterController.isConfigured(info: [
            "SUFeedURL": "https://github.com/scienceLabwork/NotchLand/releases/latest/download/appcast.xml",
            "SUPublicEDKey": "abc",
        ]))
        #expect(!UpdaterController.isConfigured(info: ["SUFeedURL": "https://example.com/appcast.xml"]))
        #expect(UpdaterController.isConfigured(info: [
            "SUFeedURL": "https://example.com/pokenotch/appcast.xml",
            "SUPublicEDKey": "abc",
        ]))
    }
}
