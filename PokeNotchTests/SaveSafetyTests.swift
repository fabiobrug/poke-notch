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

@MainActor
struct UpdateLineTests {
    @Test func aNewVersionTakesTurnsWithEverythingElse() throws {
        let (store, _) = try makeStore()
        let dates = (0..<24).map { Date(timeIntervalSince1970: 1_800_000_000 + Double($0) * StatusRotation.seconds) }
        #expect(dates.allSatisfy { store.homeStatus(now: $0).onClick == nil })
        store.updateReady = "1.4.0"
        var clicked = 0
        store.onUpdate = { clicked += 1 }
        let lines = dates.map { store.homeStatus(now: $0) }
        let announcing = lines.filter { $0.onClick != nil }
        #expect(announcing.count == 12 && announcing.allSatisfy { $0.title.contains("PokeNotch 1.4.0 is out") })
        announcing.first?.onClick?()
        #expect(clicked == 1)
        // The gym's own lines rotate by 2 or 3: none of their turns is always taken by it.
        for count in 2...3 {
            for turn in 0..<count {
                let mine = dates.filter { StatusRotation.turn(at: $0, of: count) == turn }
                #expect(mine.contains { StatusRotation.isAnnouncing(at: $0) } && mine.contains { !StatusRotation.isAnnouncing(at: $0) })
            }
        }
    }

    @Test func aBuildFromSourceNeverUpdatesItself() {
        #expect(!UpdaterController.isConfigured())
    }
}

/// Updating keeps a copy of the game: the first launch of a new version writes a
/// backup into SaveBackups/ (restorable with Import Save).
@MainActor
struct UpdateBackupTests {
    /// The test stores share one temp folder, so count what each test adds.
    private func backupCount(_ store: GameStore) -> Int {
        let folder = store.extras.directory.appendingPathComponent("SaveBackups")
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasPrefix("update-") }.count
    }

    @Test func aNewVersionBacksUpTheGameOnce() throws {
        let (store, ctx) = try makeStore()
        addMon(ctx, level: 30, speciesID: 25, types: ["electric"])
        store.defaults.set("1.3.1", forKey: "lastLaunchedVersion")
        let before = backupCount(store)

        #expect(store.backUpOnUpdate(version: "1.3.1") == nil)          // same version: nothing
        let url = try #require(store.backUpOnUpdate(version: "1.4.0"))
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(url.lastPathComponent.hasPrefix("update-from-1.3.1-"))
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(store.backUpOnUpdate(version: "1.4.0") == nil)          // only the first launch
        #expect(backupCount(store) == before + 1)
    }

    @Test func comingFromAVersionThatDidNotRecordItself() throws {
        let (store, ctx) = try makeStore()
        addMon(ctx, level: 30, speciesID: 25, types: ["electric"])
        let url = try #require(store.backUpOnUpdate(version: "1.3.1"))
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(url.lastPathComponent.hasPrefix("update-from-older-"))
    }

    @Test func aFreshInstallHasNothingToBackUp() throws {
        let (store, _) = try makeStore()
        #expect(store.backUpOnUpdate(version: "1.3.1") == nil)
        #expect(store.defaults.string(forKey: "lastLaunchedVersion") == "1.3.1")
    }
}

/// Starting a new game: the old one is always kept first, and what isn't game
/// progress stays.
@MainActor
struct NewGameTests {
    private func makeGame(in folder: URL) throws -> GameStore {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let context = ModelContext(try Persistence.makeContainer(inMemory: true))
        context.insert(GameSettings())
        context.insert(PlayerProgress())
        context.insert(ProcessedCommit(sha: "abc", repository: "me/app", author: "me", committedAt: Date()))
        let store = GameStore(context: context, extras: GameExtrasStore(url: folder.appendingPathComponent("extras.json")),
                              defaults: makeTestDefaults())
        let mon = addMon(context, level: 42, speciesID: 254)
        store.xp.playerProgress().totalXP = 9_999
        store.extras.update {
            $0.candy = 50
            $0.badges = ["kanto-brock"]
            $0.poketch.memo = "Buy milk"
            $0.poketch.walkerID = mon.uuid
            $0.gitHub.processed = ["pr:1"]
            $0.gitHub.prsMerged = 3
        }
        store.save()
        return store
    }

    private func tempFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("pokenotch-new-game-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func theOldGameIsBackedUpAndComesBack() throws {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try makeGame(in: folder)
        #expect(store.resetAccount())

        let backups = folder.appendingPathComponent("SaveBackups")
        let files = try FileManager.default.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil)
        #expect(files.count == 1)
        let file = try #require(files.first)
        #expect(file.lastPathComponent.hasPrefix("before-new-game-"))

        store.importSave(try SaveArchive.decode(Data(contentsOf: file)))
        #expect(store.allOwned().first?.level == 42)
        #expect(store.xp.playerProgress().totalXP == 9_999)
        #expect(store.extras.state.badges == ["kanto-brock"] && store.extras.state.candy == 50)
    }

    @Test func onlyTheProgressStartsOver() throws {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try makeGame(in: folder)
        #expect(store.resetAccount())

        #expect(store.needsStarter && store.allOwned().isEmpty)
        #expect(store.xp.playerProgress().totalXP == 0)
        let extras = store.extras.state
        #expect(extras.badges.isEmpty && extras.candy == 0 && extras.gitHub.prsMerged == 0)
        // Your notes and Dock stay; the Pokémon that was walking doesn't exist anymore.
        #expect(extras.poketch.memo == "Buy milk" && extras.poketch.walkerID == nil)
        // Commits and pull requests that already paid don't pay again.
        #expect(extras.gitHub.processed == ["pr:1"])
        #expect(try store.context.fetch(FetchDescriptor<ProcessedCommit>()).map(\.sha) == ["abc"])
        // It's on disk too.
        let saved = GameExtrasStore(url: folder.appendingPathComponent("extras.json")).state
        #expect(saved.badges.isEmpty && saved.poketch.memo == "Buy milk")
    }

    @Test func withoutABackupNothingIsWiped() throws {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try makeGame(in: folder)
        // A file where the backup folder should be: the copy can't be written.
        try Data().write(to: folder.appendingPathComponent("SaveBackups"))

        #expect(store.resetAccount() == false)
        #expect(store.allOwned().count == 1 && store.extras.state.badges == ["kanto-brock"])
        #expect(store.xp.playerProgress().totalXP == 9_999)
    }
}

/// A copy of the game a day, keeping the last seven.
@MainActor
struct DailyBackupTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("pokenotch-daily-\(UUID().uuidString)", isDirectory: true)
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    private func makeGame(withPokemon: Bool = true) throws -> GameStore {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let context = ModelContext(try Persistence.makeContainer(inMemory: true))
        context.insert(GameSettings())
        context.insert(PlayerProgress())
        let store = GameStore(context: context, extras: GameExtrasStore(url: folder.appendingPathComponent("extras.json")),
                              defaults: makeTestDefaults())
        if withPokemon { addMon(context, level: 30, speciesID: 123) }
        return store
    }

    private func files() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("SaveBackups").path)) ?? []).sorted()
    }

    private func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: start)! }

    @Test func onceADayAndItOpens() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try makeGame()
        let url = try #require(store.backUpDaily(now: day(0)))
        #expect(store.backUpDaily(now: day(0)) == nil && files().count == 1)
        #expect(try SaveArchive.decode(Data(contentsOf: url)).pokemon.first?.speciesID == 123)
        // A relaunch on the same day doesn't make another one; the next day does.
        #expect(try makeGame().backUpDaily(now: day(0)) == nil)
        #expect(store.backUpDaily(now: day(1)) != nil && files().count == 2)
    }

    @Test func keepsSevenAndTouchesNothingElse() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try makeGame()
        let others = ["before-new-game-2026-12-02.pokenotch", "update-from-1.3.1-2026-01-01_00-00-00.pokenotch",
                      "before-import-2020-01-01_00-00-00.pokenotch", "daily-mine.pokenotch", "daily-2020-01-01_00-00-00.txt"]
        let backups = folder.appendingPathComponent("SaveBackups")
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        for name in others { try Data("x".utf8).write(to: backups.appendingPathComponent(name)) }

        var made: [String] = []
        for n in 0..<12 { made.append(try #require(store.backUpDaily(now: day(n))).lastPathComponent) }
        #expect(files() == (others + made.suffix(7)).sorted())
    }

    @Test func nothingIsDeletedWhenTheCopyFails() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try makeGame()
        for n in 0..<7 { store.backUpDaily(now: day(n)) }
        let before = files()
        let backups = folder.appendingPathComponent("SaveBackups")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: backups.path)
        #expect(store.backUpDaily(now: day(8)) == nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: backups.path)
        #expect(files() == before)
    }

    @Test func aGameWithoutPokemonIsNotCopied() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try makeGame(withPokemon: false).backUpDaily(now: day(0)) == nil && files().isEmpty)
    }
}
