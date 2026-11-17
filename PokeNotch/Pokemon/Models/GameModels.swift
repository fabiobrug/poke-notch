//
//  GameModels.swift
//  PokeNotch
//
//  SwiftData entities for player-specific state. Static Pokémon facts come from
//  the PokéAPI (cached on disk) and are intentionally NOT duplicated here beyond
//  what's needed to render the companion offline (name, sprite path, types).
//
//  All persistence is local. No analytics, no telemetry, no cloud sync.
//

import Foundation
import SwiftData

/// A Pokémon the player owns (starter, encounter, or evolved form).
@Model
final class OwnedPokemon {
    @Attribute(.unique) var uuid: UUID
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
    /// In the active Team (up to 6) — contributes bonuses and shares XP.
    var inTeam: Bool = false
    /// Non-nil while this Pokémon is away on an expedition (can't be swapped out).
    var expeditionID: UUID?
    /// Times this Pokémon has prestiged (reset from max level). Each star gives a
    /// small permanent account-wide XP bonus.
    var prestige: Int = 0
    /// Comma-separated type slugs (e.g. "grass,poison") for offline display.
    var typesRaw: String

    init(
        uuid: UUID = UUID(),
        pokemonID: Int,
        speciesID: Int,
        name: String,
        nickname: String? = nil,
        level: Int = 1,
        currentXP: Int = 0,
        totalXP: Int = 0,
        acquiredAt: Date = Date(),
        isActive: Bool = false,
        isShiny: Bool = false,
        spriteLocalPath: String? = nil,
        evolutionChainID: Int? = nil,
        currentEvolutionStage: Int = 0,
        favorite: Bool = false,
        types: [String] = []
    ) {
        self.uuid = uuid
        self.pokemonID = pokemonID
        self.speciesID = speciesID
        self.name = name
        self.nickname = nickname
        self.level = level
        self.currentXP = currentXP
        self.totalXP = totalXP
        self.acquiredAt = acquiredAt
        self.isActive = isActive
        self.isShiny = isShiny
        self.spriteLocalPath = spriteLocalPath
        self.evolutionChainID = evolutionChainID
        self.currentEvolutionStage = currentEvolutionStage
        self.favorite = favorite
        self.typesRaw = types.joined(separator: ",")
    }

    var types: [String] {
        typesRaw.split(separator: ",").map(String.init)
    }

    var displayName: String {
        nickname?.isEmpty == false ? nickname! : name
    }
}

/// Global, cross-Pokémon player progression. Single row.
@Model
final class PlayerProgress {
    var totalXP: Int
    var lifetimeCharacters: Int
    var lifetimeCommits: Int
    /// Number of encounter milestones already unlocked (see EncounterService).
    var encountersUnlocked: Int
    /// Highest productivity-XP milestone already turned into an encounter, so
    /// restarts never regenerate the same encounter. (Legacy — encounters now trigger
    /// per source below.)
    var lastEncounterMilestoneXP: Int
    /// Highest commit / character count already turned into an encounter (per-source
    /// dedupe, so restarts don't regenerate).
    var lastEncounterCommitCount: Int = 0
    var lastEncounterCharacterCount: Int = 0
    /// Highest total-XP legendary benchmark already reached (dedupe).
    var lastLegendaryBenchmarkXP: Int = 0
    /// Highest companion level milestone already turned into a reward encounter (dedupe).
    var lastLevelMilestone: Int = 0
    var currentActivePokemonID: UUID?
    var createdAt: Date
    var lastUpdatedAt: Date

    init(
        totalXP: Int = 0,
        lifetimeCharacters: Int = 0,
        lifetimeCommits: Int = 0,
        encountersUnlocked: Int = 0,
        lastEncounterMilestoneXP: Int = 0,
        currentActivePokemonID: UUID? = nil,
        createdAt: Date = Date(),
        lastUpdatedAt: Date = Date()
    ) {
        self.totalXP = totalXP
        self.lifetimeCharacters = lifetimeCharacters
        self.lifetimeCommits = lifetimeCommits
        self.encountersUnlocked = encountersUnlocked
        self.lastEncounterMilestoneXP = lastEncounterMilestoneXP
        self.currentActivePokemonID = currentActivePokemonID
        self.createdAt = createdAt
        self.lastUpdatedAt = lastUpdatedAt
    }
}

/// One calendar day of aggregated activity. Never stores typed content — only counts.
@Model
final class DailyActivity {
    /// Start-of-day (local) used as the unique day key.
    @Attribute(.unique) var date: Date
    var characterCount: Int
    var commitCount: Int
    var xpEarned: Int

    init(date: Date, characterCount: Int = 0, commitCount: Int = 0, xpEarned: Int = 0) {
        self.date = date
        self.characterCount = characterCount
        self.commitCount = commitCount
        self.xpEarned = xpEarned
    }
}

/// A GitHub commit that has already granted XP. Guarantees idempotency by SHA.
@Model
final class ProcessedCommit {
    @Attribute(.unique) var sha: String
    var repository: String
    var author: String
    var committedAt: Date
    var processedAt: Date

    init(sha: String, repository: String, author: String, committedAt: Date, processedAt: Date = Date()) {
        self.sha = sha
        self.repository = repository
        self.author = author
        self.committedAt = committedAt
        self.processedAt = processedAt
    }
}

/// Tunable game rules (the spec's "AppSettings"). Single row; distinct from
/// `NotchSettings` (notch UI prefs in UserDefaults inherited from the fork).
@Model
final class GameSettings {
    var xpPerCommit: Int
    var charactersPerXP: Int
    var encounterIntervalXP: Int
    var keyboardTrackingEnabled: Bool
    var githubTrackingEnabled: Bool
    var mediaEnabled: Bool
    var soundEnabled: Bool
    var animationsEnabled: Bool
    var shinyEnabled: Bool
    /// 1-in-N chance of a shiny on encounter.
    var shinyOdds: Int
    /// Highest generation included in the encounter pool (1 = Gen I only).
    var maxGeneration: Int
    /// Connected GitHub account (public metadata only; token lives in the Keychain).
    var githubUsername: String
    var githubAvatarURL: String

    init(
        xpPerCommit: Int = 50,
        charactersPerXP: Int = 100,
        encounterIntervalXP: Int = 500,
        keyboardTrackingEnabled: Bool = false,
        githubTrackingEnabled: Bool = false,
        mediaEnabled: Bool = true,
        soundEnabled: Bool = true,
        animationsEnabled: Bool = true,
        shinyEnabled: Bool = true,
        shinyOdds: Int = 512,
        maxGeneration: Int = 9,
        githubUsername: String = "",
        githubAvatarURL: String = ""
    ) {
        self.xpPerCommit = xpPerCommit
        self.charactersPerXP = charactersPerXP
        self.encounterIntervalXP = encounterIntervalXP
        self.keyboardTrackingEnabled = keyboardTrackingEnabled
        self.githubTrackingEnabled = githubTrackingEnabled
        self.mediaEnabled = mediaEnabled
        self.soundEnabled = soundEnabled
        self.animationsEnabled = animationsEnabled
        self.shinyEnabled = shinyEnabled
        self.shinyOdds = shinyOdds
        self.maxGeneration = maxGeneration
        self.githubUsername = githubUsername
        self.githubAvatarURL = githubAvatarURL
    }
}

/// A pending encounter the player hasn't resolved yet. Persisted so encounters
/// survive app restarts and are never lost.
@Model
final class PendingEncounter {
    @Attribute(.unique) var uuid: UUID
    var pokemonID: Int
    var speciesID: Int
    var name: String
    var isShiny: Bool
    var spriteLocalPath: String?
    var evolutionChainID: Int?
    var typesRaw: String
    var createdAt: Date
    /// The milestone XP that produced this encounter (dedupe key).
    var milestoneXP: Int
    /// PokéAPI capture rate 0–255 (drives the catch chance).
    var captureRate: Int = CaptureService.defaultCaptureRate

    init(
        uuid: UUID = UUID(),
        pokemonID: Int,
        speciesID: Int,
        name: String,
        isShiny: Bool = false,
        spriteLocalPath: String? = nil,
        evolutionChainID: Int? = nil,
        types: [String] = [],
        createdAt: Date = Date(),
        milestoneXP: Int,
        captureRate: Int = CaptureService.defaultCaptureRate
    ) {
        self.uuid = uuid
        self.pokemonID = pokemonID
        self.speciesID = speciesID
        self.name = name
        self.isShiny = isShiny
        self.spriteLocalPath = spriteLocalPath
        self.evolutionChainID = evolutionChainID
        self.typesRaw = types.joined(separator: ",")
        self.createdAt = createdAt
        self.milestoneXP = milestoneXP
        self.captureRate = captureRate
    }

    var types: [String] { typesRaw.split(separator: ",").map(String.init) }
}

/// An active goal-based expedition: complete `goalAmount` commits/characters within
/// `timeLimit` to bring back a tier-appropriate encounter.
@Model
final class Expedition {
    @Attribute(.unique) var id: UUID
    var typeID: String
    var name: String
    var tierRaw: Int
    var goalKindRaw: String
    var goalAmount: Int
    var timeLimit: TimeInterval
    var startedAt: Date
    /// Baselines captured at start, to measure progress by delta.
    var startCommits: Int
    var startCharacters: Int
    /// Set the moment the goal is first met within the time limit.
    var completedAt: Date?
    /// Comma-separated member UUIDs on this expedition.
    var memberIDsRaw: String

    init(
        id: UUID = UUID(),
        typeID: String,
        name: String,
        tier: Int,
        goalKind: String,
        goalAmount: Int,
        timeLimit: TimeInterval,
        startedAt: Date = Date(),
        startCommits: Int,
        startCharacters: Int,
        memberIDs: [UUID]
    ) {
        self.id = id
        self.typeID = typeID
        self.name = name
        self.tierRaw = tier
        self.goalKindRaw = goalKind
        self.goalAmount = goalAmount
        self.timeLimit = timeLimit
        self.startedAt = startedAt
        self.startCommits = startCommits
        self.startCharacters = startCharacters
        self.completedAt = nil
        self.memberIDsRaw = memberIDs.map(\.uuidString).joined(separator: ",")
    }

    var goalKind: ExpeditionGoalKind { ExpeditionGoalKind(rawValue: goalKindRaw) ?? .characters }
    var tier: ExpeditionTier { ExpeditionTier(rawValue: tierRaw) ?? .common }
    var memberIDs: [UUID] { memberIDsRaw.split(separator: ",").compactMap { UUID(uuidString: String($0)) } }
}
