//
//  SaveArchive.swift
//  PokeNotch
//
//  Portable save file (`.pokenotch`, JSON): every SwiftData record plus the
//  extras.json side-state. JSON (not a copy of the SQLite files) so a save
//  survives schema versions and can be inspected by hand. Never contains tokens
//  or typed content — only the game state the store already holds.
//

import Combine
import Foundation
import SwiftData
import os

nonisolated struct SaveArchive: Codable, Sendable {
    static let formatID = "pokenotch-save"
    static let currentVersion = 1
    static let fileExtension = "pokenotch"

    var format = SaveArchive.formatID
    var version = SaveArchive.currentVersion
    var exportedAt: Date
    var appVersion: String
    var pokemon: [PokemonRecord]
    var progress: ProgressRecord?
    var days: [DayRecord]
    var commits: [CommitRecord]
    var settings: SettingsRecord?
    var encounters: [EncounterRecord]
    var extras: GameExtrasState
    /// League fights (nil in saves from before they were kept).
    var fights: [LeagueFight]?

    nonisolated struct PokemonRecord: Codable, Sendable, Equatable {
        var uuid: UUID
        var pokemonID: Int
        var speciesID: Int
        var name: String
        var nickname: String?
        var level: Int
        var currentXP: Int
        var totalXP: Int
        var acquiredAt: Date
        var isActive: Bool
        var isShiny: Bool
        var spriteLocalPath: String?
        var evolutionChainID: Int?
        var currentEvolutionStage: Int
        var favorite: Bool
        var inTeam: Bool
        var prestige: Int
        var typesRaw: String
    }

    nonisolated struct ProgressRecord: Codable, Sendable, Equatable {
        var totalXP: Int
        var lifetimeCharacters: Int
        var lifetimeCommits: Int
        var encountersUnlocked: Int
        var lastEncounterMilestoneXP: Int
        var lastEncounterCommitCount: Int
        var lastEncounterCharacterCount: Int
        var lastLegendaryBenchmarkXP: Int
        var lastLevelMilestone: Int
        var currentActivePokemonID: UUID?
        var createdAt: Date
        var lastUpdatedAt: Date
    }

    nonisolated struct DayRecord: Codable, Sendable, Equatable {
        var date: Date
        var characterCount: Int
        var commitCount: Int
        var xpEarned: Int
    }

    nonisolated struct CommitRecord: Codable, Sendable, Equatable {
        var sha: String
        var repository: String
        var author: String
        var committedAt: Date
        var processedAt: Date
    }

    nonisolated struct SettingsRecord: Codable, Sendable, Equatable {
        var xpPerCommit: Int
        var charactersPerXP: Int
        var encounterIntervalXP: Int
        var keyboardTrackingEnabled: Bool
        var githubTrackingEnabled: Bool
        var mediaEnabled: Bool
        var soundEnabled: Bool
        var animationsEnabled: Bool
        var shinyEnabled: Bool
        var shinyOdds: Int
        var maxGeneration: Int
        var githubUsername: String
        var githubAvatarURL: String
    }

    nonisolated struct EncounterRecord: Codable, Sendable, Equatable {
        var uuid: UUID
        var pokemonID: Int
        var speciesID: Int
        var name: String
        var isShiny: Bool
        var spriteLocalPath: String?
        var evolutionChainID: Int?
        var typesRaw: String
        var createdAt: Date
        var milestoneXP: Int
        var captureRate: Int
    }

    enum ArchiveError: LocalizedError {
        case notASave
        case newerVersion(Int)

        var errorDescription: String? {
            switch self {
            case .notASave: "This file isn't a PokeNotch save."
            case .newerVersion(let v): "This save was made by a newer PokeNotch (format \(v)). Update the app first."
            }
        }
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    func encoded() throws -> Data { try Self.encoder().encode(self) }

    static func decode(_ data: Data) throws -> SaveArchive {
        let archive: SaveArchive
        do {
            archive = try decoder().decode(SaveArchive.self, from: data)
        } catch {
            throw ArchiveError.notASave
        }
        guard archive.format == formatID else { throw ArchiveError.notASave }
        guard archive.version <= currentVersion else { throw ArchiveError.newerVersion(archive.version) }
        return archive
    }

    /// Sprite paths are absolute; re-root them under this Mac's sprite folder so a
    /// save moved between machines (or user accounts) still finds its sprites.
    static func rerootSpritePath(_ path: String?, spritesRoot: URL = AppPaths.sprites) -> String? {
        guard let path, let range = path.range(of: "/Sprites/") else { return path }
        return spritesRoot.appendingPathComponent(String(path[range.upperBound...])).path
    }
}

// MARK: - Export / import

extension GameStore {
    /// Snapshot of the whole game (SwiftData + extras).
    func makeSaveArchive(now: Date = Date()) -> SaveArchive {
        let pokemon = everyOwned().map {
            SaveArchive.PokemonRecord(
                uuid: $0.uuid, pokemonID: $0.pokemonID, speciesID: $0.speciesID, name: $0.name,
                nickname: $0.nickname, level: $0.level, currentXP: $0.currentXP, totalXP: $0.totalXP,
                acquiredAt: $0.acquiredAt, isActive: $0.isActive, isShiny: $0.isShiny,
                spriteLocalPath: $0.spriteLocalPath, evolutionChainID: $0.evolutionChainID,
                currentEvolutionStage: $0.currentEvolutionStage, favorite: $0.favorite,
                inTeam: $0.inTeam, prestige: $0.prestige, typesRaw: $0.typesRaw)
        }
        let progress = (try? context.fetch(FetchDescriptor<PlayerProgress>()))?.first.map {
            SaveArchive.ProgressRecord(
                totalXP: $0.totalXP, lifetimeCharacters: $0.lifetimeCharacters, lifetimeCommits: $0.lifetimeCommits,
                encountersUnlocked: $0.encountersUnlocked, lastEncounterMilestoneXP: $0.lastEncounterMilestoneXP,
                lastEncounterCommitCount: $0.lastEncounterCommitCount,
                lastEncounterCharacterCount: $0.lastEncounterCharacterCount,
                lastLegendaryBenchmarkXP: $0.lastLegendaryBenchmarkXP, lastLevelMilestone: $0.lastLevelMilestone,
                currentActivePokemonID: $0.currentActivePokemonID, createdAt: $0.createdAt,
                lastUpdatedAt: $0.lastUpdatedAt)
        }
        let days = ((try? context.fetch(FetchDescriptor<DailyActivity>())) ?? []).map {
            SaveArchive.DayRecord(date: $0.date, characterCount: $0.characterCount,
                                  commitCount: $0.commitCount, xpEarned: $0.xpEarned)
        }
        let commits = ((try? context.fetch(FetchDescriptor<ProcessedCommit>())) ?? []).map {
            SaveArchive.CommitRecord(sha: $0.sha, repository: $0.repository, author: $0.author,
                                     committedAt: $0.committedAt, processedAt: $0.processedAt)
        }
        let settings = (try? context.fetch(FetchDescriptor<GameSettings>()))?.first.map {
            SaveArchive.SettingsRecord(
                xpPerCommit: $0.xpPerCommit, charactersPerXP: $0.charactersPerXP,
                encounterIntervalXP: $0.encounterIntervalXP, keyboardTrackingEnabled: $0.keyboardTrackingEnabled,
                githubTrackingEnabled: $0.githubTrackingEnabled, mediaEnabled: $0.mediaEnabled,
                soundEnabled: $0.soundEnabled, animationsEnabled: $0.animationsEnabled,
                shinyEnabled: $0.shinyEnabled, shinyOdds: $0.shinyOdds, maxGeneration: $0.maxGeneration,
                githubUsername: $0.githubUsername, githubAvatarURL: $0.githubAvatarURL)
        }
        let encounters = pendingEncounters().map {
            SaveArchive.EncounterRecord(
                uuid: $0.uuid, pokemonID: $0.pokemonID, speciesID: $0.speciesID, name: $0.name,
                isShiny: $0.isShiny, spriteLocalPath: $0.spriteLocalPath, evolutionChainID: $0.evolutionChainID,
                typesRaw: $0.typesRaw, createdAt: $0.createdAt, milestoneXP: $0.milestoneXP,
                captureRate: $0.captureRate)
        }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        return SaveArchive(exportedAt: now, appVersion: version, pokemon: pokemon, progress: progress,
                           days: days, commits: commits, settings: settings, encounters: encounters,
                           extras: extras.state, fights: fightLog.all())
    }

    /// Writes the save to `url`.
    func exportSave(to url: URL) throws {
        try makeSaveArchive().encoded().write(to: url, options: .atomic)
        Log.app.info("save exported (\(self.allOwned().count) Pokémon)")
    }

    /// The first launch of a new version saves a copy of the game first
    /// (SaveBackups/update-from-<old>-<time>.pokenotch), so an update can always be
    /// undone with Import Save. Versions before 1.3.1 didn't record themselves: an
    /// unknown last version with a game already in progress counts as an update.
    @discardableResult
    func backUpOnUpdate(version: String) -> URL? {
        let key = "lastLaunchedVersion"
        let last = defaults.string(forKey: key)
        defaults.set(version, forKey: key)
        guard last != version else { return nil }
        if last == nil && allOwned().isEmpty { return nil }   // a fresh install
        return writeAutomaticBackup(reason: "update-from-\(last ?? "older")")
    }

    static var dailyBackupsKept: Int { 7 }

    /// One copy of the game a day (SaveBackups/daily-<time>.pokenotch), keeping the
    /// last seven. Only the daily copies are ever deleted, and only after today's is
    /// written: the ones from updates, imports and new games stay.
    @discardableResult
    func backUpDaily(now: Date = Date()) -> URL? {
        guard !extras.isUserSaveUnderTests, !allOwned().isEmpty else { return nil }
        let today = "daily-" + Persistence.timestamp(now).prefix(10)
        guard !dailyBackups().contains(where: { $0.lastPathComponent.hasPrefix(today) }),
              let url = writeAutomaticBackup(reason: "daily", now: now) else { return nil }
        for old in dailyBackups().dropFirst(Self.dailyBackupsKept) where old.lastPathComponent != url.lastPathComponent {
            try? FileManager.default.removeItem(at: old)
        }
        return url
    }

    /// The daily copies, newest first (their names sort by date).
    private func dailyBackups() -> [URL] {
        let folder = extras.directory.appendingPathComponent("SaveBackups", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.wholeMatch(of: /daily-\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}\.pokenotch/) != nil }
            .sorted(by: >)
            .map { folder.appendingPathComponent($0) }
    }

    /// A safety copy written automatically before an import replaces everything.
    @discardableResult
    func writeAutomaticBackup(reason: String, now: Date = Date()) -> URL? {
        let folder = extras.directory.appendingPathComponent("SaveBackups", isDirectory: true)
        AppPaths.ensureDirectory(folder)
        let url = folder.appendingPathComponent("\(reason)-\(Persistence.timestamp(now)).\(SaveArchive.fileExtension)")
        do {
            try exportSave(to: url)
            return url
        } catch {
            Log.app.error("automatic backup failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Replaces the whole game with `archive` (the current game is backed up first).
    func importSave(_ archive: SaveArchive) {
        writeAutomaticBackup(reason: "before-import")

        for mon in everyOwned() { context.delete(mon) }
        for encounter in pendingEncounters() { context.delete(encounter) }
        for model in (try? context.fetch(FetchDescriptor<PlayerProgress>())) ?? [] { context.delete(model) }
        for model in (try? context.fetch(FetchDescriptor<DailyActivity>())) ?? [] { context.delete(model) }
        for model in (try? context.fetch(FetchDescriptor<ProcessedCommit>())) ?? [] { context.delete(model) }
        for model in (try? context.fetch(FetchDescriptor<Expedition>())) ?? [] { context.delete(model) }
        for model in (try? context.fetch(FetchDescriptor<GameSettings>())) ?? [] { context.delete(model) }
        save()

        for r in archive.pokemon {
            let mon = OwnedPokemon(
                uuid: r.uuid, pokemonID: r.pokemonID, speciesID: r.speciesID, name: r.name,
                nickname: r.nickname, level: r.level, currentXP: r.currentXP, totalXP: r.totalXP,
                acquiredAt: r.acquiredAt, isActive: r.isActive, isShiny: r.isShiny,
                spriteLocalPath: SaveArchive.rerootSpritePath(r.spriteLocalPath),
                evolutionChainID: r.evolutionChainID, currentEvolutionStage: r.currentEvolutionStage,
                favorite: r.favorite)
            mon.typesRaw = r.typesRaw
            mon.inTeam = r.inTeam
            mon.prestige = r.prestige
            context.insert(mon)
        }
        if let p = archive.progress {
            let progress = PlayerProgress(
                totalXP: p.totalXP, lifetimeCharacters: p.lifetimeCharacters, lifetimeCommits: p.lifetimeCommits,
                encountersUnlocked: p.encountersUnlocked, lastEncounterMilestoneXP: p.lastEncounterMilestoneXP,
                currentActivePokemonID: p.currentActivePokemonID, createdAt: p.createdAt,
                lastUpdatedAt: p.lastUpdatedAt)
            progress.lastEncounterCommitCount = p.lastEncounterCommitCount
            progress.lastEncounterCharacterCount = p.lastEncounterCharacterCount
            progress.lastLegendaryBenchmarkXP = p.lastLegendaryBenchmarkXP
            progress.lastLevelMilestone = p.lastLevelMilestone
            context.insert(progress)
        }
        for d in archive.days {
            context.insert(DailyActivity(date: d.date, characterCount: d.characterCount,
                                         commitCount: d.commitCount, xpEarned: d.xpEarned))
        }
        for c in archive.commits {
            context.insert(ProcessedCommit(sha: c.sha, repository: c.repository, author: c.author,
                                           committedAt: c.committedAt, processedAt: c.processedAt))
        }
        if let s = archive.settings {
            context.insert(GameSettings(
                xpPerCommit: s.xpPerCommit, charactersPerXP: s.charactersPerXP,
                encounterIntervalXP: s.encounterIntervalXP, keyboardTrackingEnabled: s.keyboardTrackingEnabled,
                githubTrackingEnabled: s.githubTrackingEnabled, mediaEnabled: s.mediaEnabled,
                soundEnabled: s.soundEnabled, animationsEnabled: s.animationsEnabled,
                shinyEnabled: s.shinyEnabled, shinyOdds: s.shinyOdds, maxGeneration: s.maxGeneration,
                githubUsername: s.githubUsername, githubAvatarURL: s.githubAvatarURL))
        }
        for e in archive.encounters {
            context.insert(PendingEncounter(
                uuid: e.uuid, pokemonID: e.pokemonID, speciesID: e.speciesID, name: e.name, isShiny: e.isShiny,
                spriteLocalPath: SaveArchive.rerootSpritePath(e.spriteLocalPath),
                evolutionChainID: e.evolutionChainID, types: e.typesRaw.split(separator: ",").map(String.init),
                createdAt: e.createdAt, milestoneXP: e.milestoneXP, captureRate: e.captureRate))
        }
        save()
        extras.replace(with: archive.extras)
        fightLog.replace(with: archive.fights ?? [])

        battle = nil
        raidHit = nil
        currentEncounter = nil
        forgetEvolutions()
        resyncLiveCounters()
        refresh()
        refreshEncounter()
        findKeyItems()
        objectWillChange.send()
        Log.app.info("save imported (\(archive.pokemon.count) Pokémon)")
    }
}
