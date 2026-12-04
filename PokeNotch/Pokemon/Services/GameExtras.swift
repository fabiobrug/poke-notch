//
//  GameExtras.swift
//  PokeNotch
//
//  Small side-state for the productivity perks (candy, Pokédex, daily quest
//  counters, battles). Kept in a JSON file next to the SwiftData store instead of
//  new @Model attributes, so it never forces a store migration.
//

import Foundation
import os

nonisolated struct GameExtrasState: Codable, Sendable {
    var candy = 0
    var caughtSpecies: Set<Int> = []

    /// Start-of-day the counters below belong to.
    var counterDay: Date?
    var catchesToday = 0
    var fedToday = 0
    var transfersToday = 0
    var claimedQuestIDs: [String] = []
    var allClearClaimed = false

    // Battles & raids
    var raid: RaidState?
    var raidsWon = 0
    var badges: Set<String> = []
    var gymWins: [String: Int] = [:]
    var battleEnergy = BattleEnergy.starting
    /// Lifetime counts at the last energy grant (nil until first run).
    var energyCharMark: Int?
    var energyCommitMark: Int?
    /// Base stats cache keyed by PokéAPI pokemon id (for battles offline).
    var baseStats: [Int: BaseStats] = [:]
    /// Level-up learnsets keyed by PokéAPI pokemon id (battle moves, offline).
    /// (Renamed from `learnsets`, whose entries used the wrong game's levels.)
    var learnsetCache: [Int: [LearnEntry]] = [:]
    /// A defeated raid boss waiting to be caught, and the Premier Balls earned.
    var raidCatchSpeciesID: Int?
    var raidCatchBalls = 0
    /// The player's chosen team order (drag & drop in Team → Manage).
    var teamOrder: [UUID] = []
    /// Pre-battle send-out order per challenge (BattleLineupContext.key → party ids).
    var battleLineups: [String: [UUID]] = [:]
    /// Pokémon League: the run in progress, regions conquered, Hall of Fame.
    var leagueRun: LeagueRun?
    var champions: Set<String> = []
    var hallOfFame: [HallOfFameEntry] = []

    // Newer features (see GameExtras+Features.swift)
    var bond = BondState()
    /// Species seen (encountered, fought, hatched) — the Pokédex "seen" column.
    var seenSpecies: Set<Int> = []
    /// Pokédex completion rewards already paid ("kanto-50" = Kanto 50%).
    var dexRewards: Set<String> = []
    var nursery = NurseryState()
    var gitHub = GitHubPlusState()
    /// Days (DayKey) whose meetings count toward the streak.
    var meetingDays: Set<String> = []
    /// Per-day activity counters (DayKey → log) for the Trainer Card.
    var dayLogs: [String: DayLog] = [:]
    var tower = TowerState()
    var mega = MegaState()
    /// Why each pending encounter appeared (encounter uuid → line).
    var encounterNotes: [String: String] = [:]
    /// Each pending encounter's level (encounter uuid → level; see WildLevels).
    var encounterLevels: [String: Int] = [:]
    /// The Pokétch widget dock (see PoketchState.swift).
    var poketch = PoketchState()
    /// Your trainer look, running items and random trainer battle counters.
    var trainer = TrainerState()
    /// Pokémon League Network: your gyms, ranks, PDL, challengers, rivals, legacy.
    var leagueNetwork = LeagueNetworkState()
    /// Moves you picked for a Pokémon (uuid → move slugs, in order). Missing = automatic.
    var moveChoices: [String: [String]] = [:]
    /// Real heights (PokéAPI pokemon id → decimeters), for drawing Pokémon to scale.
    var heights: [Int: Int] = [:]
    /// Regions whose starter Egg you've taken (eight badges).
    var starterEggs: Set<String> = []
    /// Gym Leaders' moves each Pokémon can learn (PokéAPI pokemon id → slugs, offline).
    /// Rename it if LeaderMoves changes, so it's looked up again.
    var leaderMoveCache: [Int: [String]] = [:]
    /// Evolutions put off with "Later" (Pokémon uuid → its level then): it's offered
    /// again at the next level.
    var evolutionLater: [String: Int] = [:]
    /// Key Items, fusions and forms (see KeyItems.swift).
    var bag = BagState()

    init() {}

    // Tolerant decoding: every key is optional so adding fields never wipes saves.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        candy = try c.decodeIfPresent(Int.self, forKey: .candy) ?? 0
        caughtSpecies = try c.decodeIfPresent(Set<Int>.self, forKey: .caughtSpecies) ?? []
        counterDay = try c.decodeIfPresent(Date.self, forKey: .counterDay)
        catchesToday = try c.decodeIfPresent(Int.self, forKey: .catchesToday) ?? 0
        fedToday = try c.decodeIfPresent(Int.self, forKey: .fedToday) ?? 0
        transfersToday = try c.decodeIfPresent(Int.self, forKey: .transfersToday) ?? 0
        claimedQuestIDs = try c.decodeIfPresent([String].self, forKey: .claimedQuestIDs) ?? []
        allClearClaimed = try c.decodeIfPresent(Bool.self, forKey: .allClearClaimed) ?? false
        raid = try? c.decodeIfPresent(RaidState.self, forKey: .raid)
        raidsWon = try c.decodeIfPresent(Int.self, forKey: .raidsWon) ?? 0
        badges = try c.decodeIfPresent(Set<String>.self, forKey: .badges) ?? []
        gymWins = try c.decodeIfPresent([String: Int].self, forKey: .gymWins) ?? [:]
        battleEnergy = try c.decodeIfPresent(Int.self, forKey: .battleEnergy) ?? BattleEnergy.starting
        energyCharMark = try c.decodeIfPresent(Int.self, forKey: .energyCharMark)
        energyCommitMark = try c.decodeIfPresent(Int.self, forKey: .energyCommitMark)
        baseStats = (try? c.decodeIfPresent([Int: BaseStats].self, forKey: .baseStats)) ?? [:]
        learnsetCache = (try? c.decodeIfPresent([Int: [LearnEntry]].self, forKey: .learnsetCache)) ?? [:]
        raidCatchSpeciesID = try c.decodeIfPresent(Int.self, forKey: .raidCatchSpeciesID)
        raidCatchBalls = try c.decodeIfPresent(Int.self, forKey: .raidCatchBalls) ?? 0
        teamOrder = (try? c.decodeIfPresent([UUID].self, forKey: .teamOrder)) ?? []
        battleLineups = c.value(.battleLineups, or: [:])
        leagueRun = try? c.decodeIfPresent(LeagueRun.self, forKey: .leagueRun)
        champions = (try? c.decodeIfPresent(Set<String>.self, forKey: .champions)) ?? []
        hallOfFame = (try? c.decodeIfPresent([HallOfFameEntry].self, forKey: .hallOfFame)) ?? []
        bond = c.value(.bond, or: BondState())
        seenSpecies = c.value(.seenSpecies, or: [])
        dexRewards = c.value(.dexRewards, or: [])
        nursery = c.value(.nursery, or: NurseryState())
        gitHub = c.value(.gitHub, or: GitHubPlusState())
        meetingDays = c.value(.meetingDays, or: [])
        dayLogs = c.value(.dayLogs, or: [:])
        tower = c.value(.tower, or: TowerState())
        mega = c.value(.mega, or: MegaState())
        encounterNotes = c.value(.encounterNotes, or: [:])
        encounterLevels = c.value(.encounterLevels, or: [:])
        poketch = c.value(.poketch, or: PoketchState())
        trainer = c.value(.trainer, or: TrainerState())
        leagueNetwork = c.value(.leagueNetwork, or: LeagueNetworkState())
        moveChoices = c.value(.moveChoices, or: [:])
        heights = c.value(.heights, or: [:])
        starterEggs = c.value(.starterEggs, or: [])
        leaderMoveCache = c.value(.leaderMoveCache, or: [:])
        evolutionLater = c.value(.evolutionLater, or: [:])
        bag = c.value(.bag, or: BagState())
    }

    /// Adds to today's activity log.
    mutating func log(now: Date = Date(), _ body: (inout DayLog) -> Void) {
        let key = DayKey.string(for: now)
        var entry = dayLogs[key] ?? DayLog()
        body(&entry)
        dayLogs[key] = entry
    }

    /// The side-state of a new game: everything from zero, except what isn't progress
    /// (the Pokétch and PokéDock) and what GitHub already paid for.
    func newGame() -> GameExtrasState {
        var fresh = GameExtrasState()
        fresh.poketch = poketch
        fresh.poketch.walkerID = nil
        fresh.gitHub.processed = gitHub.processed
        fresh.gitHub.commitKeys = gitHub.commitKeys
        fresh.gitHub.repoLanguages = gitHub.repoLanguages
        return fresh
    }

    /// Resets the daily counters when the day changes.
    mutating func rollDay(now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        guard counterDay != today else { return }
        counterDay = today
        catchesToday = 0
        fedToday = 0
        transfersToday = 0
        claimedQuestIDs = []
        allClearClaimed = false
    }
}

@MainActor
final class GameExtrasStore {
    private(set) var state: GameExtrasState
    private let url: URL
    /// Folder holding extras.json — backups are written next to it (tests use a temp folder).
    var directory: URL { url.deletingLastPathComponent() }
    /// League fights (see FightLog): "fights.jsonl" next to extras.json.
    var fightLogURL: URL {
        let name = url.deletingPathExtension().lastPathComponent
        return directory.appendingPathComponent(name == "extras" ? "fights.jsonl" : "\(name)-fights.jsonl")
    }

    nonisolated init(url: URL = AppPaths.applicationSupport.appendingPathComponent("extras.json")) {
        self.url = url
        if let data = try? Data(contentsOf: url) {
            if let decoded = try? JSONDecoder().decode(GameExtrasState.self, from: data) {
                state = decoded
            } else {
                // Never silently lose a save: keep the unreadable file aside.
                try? data.write(to: url.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))"))
                state = GameExtrasState()
            }
        } else {
            state = GameExtrasState()
        }
    }

    /// Mutates the state (rolling the day first) and persists it.
    func update(now: Date = Date(), _ body: (inout GameExtrasState) -> Void) {
        state.rollDay(now: now)
        body(&state)
        persist()
    }

    /// Rolls the daily counters over (persisting only when the day actually changed).
    func rollDayIfNeeded(now: Date = Date()) {
        guard state.counterDay != Calendar.current.startOfDay(for: now) else { return }
        update(now: now) { _ in }
    }

    /// Replaces the whole side-state (save import, new game).
    func replace(with newState: GameExtrasState) {
        state = newState
        persist()
    }

    /// Unit tests run inside the app, whose own GameStore loads the user's real
    /// extras.json: it may read it but must never write it back.
    var isUserSaveUnderTests: Bool {
        AppRuntime.isRunningTests
            && url.standardizedFileURL == AppPaths.applicationSupport.appendingPathComponent("extras.json").standardizedFileURL
    }

    private func persist() {
        guard !isUserSaveUnderTests else { return }
        AppPaths.ensureDirectory(url.deletingLastPathComponent())
        do {
            try JSONEncoder().encode(state).write(to: url, options: .atomic)
        } catch {
            Log.pokemon.error("extras save failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
