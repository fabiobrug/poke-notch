//
//  TeamBonus.swift
//  PokeNotch
//
//  Passive bonuses granted by the active Team (up to 6 Pokémon). The core mechanic:
//  having **2+ members of the same type** activates that type's specific buff. A
//  legendary amplifies every buff (only ONE allowed). Team *composition* matters too:
//  a full 6/6 squad and a diverse (6+ types) squad each grant extra. Pure value logic.
//

import Foundation

nonisolated struct TeamMemberSnapshot: Sendable, Equatable {
    let level: Int
    let types: [String]
    let isLegendary: Bool

    init(level: Int, types: [String], isLegendary: Bool = false) {
        self.level = level
        self.types = types
        self.isLegendary = isLegendary
    }
}

nonisolated struct TeamBonus: Sendable, Equatable {
    /// Multiplier applied to keyboard XP (>= 1).
    var keyboardMultiplier: Double
    /// Multiplier applied to commit XP (>= 1).
    var commitMultiplier: Double
    /// Fraction of the active companion's XP each other team member also receives.
    var sharedXPFraction: Double
    /// Chance (0–1) each milestone encounter spawns a bonus extra encounter.
    var encounterRateBonus: Double
    /// Multiplier applied to ALL XP on top of the source-specific ones (Dragon).
    var allXPMultiplier: Double
    /// Fraction improvement to shiny odds — lowers the 1-in-N denominator (Ghost/Dark).
    var shinyLuckBonus: Double
    /// Additive bonus to catch probability (Steel).
    var captureBonus: Double
    /// Fraction the expedition timer is shortened by (Ice).
    var expeditionSpeedup: Double
    /// Extra Poké Ball throws per encounter (Fairy). Hard-capped so it stays fair.
    var captureAttemptsBonus: Int
    /// The keyboard character buffer survives app restarts (Rock/Ground).
    var preservesBuffer: Bool
    /// Typing bursts grant a temporary keyboard bonus (Fighting).
    var comboEnabled: Bool
    /// A slow passive XP trickle while active (Poison).
    var trickleEnabled: Bool
    /// True when a legendary is amplifying the buffs.
    var legendaryBoosted: Bool
    /// True when the full 6/6 squad bonus is active.
    var fullTeam: Bool
    /// True when the squad covers 6+ distinct types (diversity bonus).
    var diverse: Bool

    static let none = TeamBonus(
        keyboardMultiplier: 1, commitMultiplier: 1, sharedXPFraction: 0, encounterRateBonus: 0,
        allXPMultiplier: 1, shinyLuckBonus: 0, captureBonus: 0, expeditionSpeedup: 0,
        captureAttemptsBonus: 0, preservesBuffer: false, comboEnabled: false, trickleEnabled: false,
        legendaryBoosted: false, fullTeam: false, diverse: false)
}

/// One activated type synergy (2+ members share `type`), for display.
nonisolated struct TeamSynergy: Sendable, Equatable, Identifiable {
    let type: String
    let category: TeamBuffCategory
    let count: Int
    var id: String { type }
}

nonisolated enum TeamBuffCategory: String, Sendable, CaseIterable {
    case keyboard, commit, shared, encounter, versatility

    var label: String {
        switch self {
        case .keyboard: "Keyboard XP"
        case .commit: "Commit XP"
        case .shared: "Shared XP"
        case .encounter: "Encounters"
        case .versatility: "Versatility"
        }
    }

    var icon: String {
        switch self {
        case .keyboard: "keyboard"
        case .commit: "arrow.triangle.branch"
        case .shared: "arrow.triangle.2.circlepath"
        case .encounter: "sparkles"
        case .versatility: "circle.grid.cross"
        }
    }
}

nonisolated enum TeamBonusCalculator {
    static let maxTeamSize = 6
    static let maxLegendaries = 1

    /// Each type routes to exactly one buff category. Two-or-more members sharing a
    /// type activate that category's buff. `normal` is versatility (spread over all).
    static let keyboardTypes: Set<String> = ["electric", "psychic", "fairy", "flying"]
    static let commitTypes: Set<String>   = ["steel", "fighting", "rock", "ground", "dragon"]
    static let sharedTypes: Set<String>   = ["grass", "water", "bug", "ice"]
    static let encounterTypes: Set<String> = ["fire", "dark", "ghost", "poison"]

    /// Per-activated-type buff amounts.
    static let keyboardPerPair = 0.35
    static let commitPerPair = 0.20
    static let sharedPerPair = 0.05
    static let encounterPerPair = 0.05
    /// Special per-type effect amounts (per activated type, before boosts).
    static let dragonPerPair = 0.05      // Dragon → all-XP multiplier
    static let shinyPerPair = 0.15       // Ghost/Dark → shiny luck
    static let capturePerPair = 0.08     // Steel → catch chance
    static let icePerPair = 0.10         // Ice → expedition speedup
    static let bugPerPair = 0.05         // Bug → extra shared XP
    static let groundPerPair = 0.05      // Ground → extra bonus-encounter chance
    static let normalPerPair = 0.06      // Normal → versatility (spread across all)
    static let shinyTypes: Set<String> = ["ghost", "dark"]
    /// Baseline shared XP any non-empty team gives, before type synergies.
    static let baseSharedFraction = 0.15
    static let maxSharedFraction = 0.60
    static let maxShinyLuck = 0.75
    static let maxCaptureBonus = 0.50
    static let maxExpeditionSpeedup = 0.60
    /// Hard cap on the keyboard/commit multipliers so stacking can't run away.
    static let maxXPMultiplier = 3.0
    /// Typing gets a higher ceiling than commits (it was the weaker XP source).
    static let maxKeyboardMultiplier = 4.0
    /// A legendary in the team multiplies every buff. "Por ter lendário aumenta o buff."
    static let legendaryBoost = 1.5
    /// A "type storm": 3+ of one type counts as this much of a pair (extra oomph).
    static let trioStrength = 1.5
    /// A full 6/6 squad multiplies the core buffs by this.
    static let fullTeamFactor = 1.05
    /// Flat bonus to keyboard & commit for a diverse (6+ distinct types) squad.
    static let diversityBonus = 0.15
    static let diversityTypeThreshold = 6
    /// Average team level → a perceptible (capped) bonus to keyboard & commit.
    static let avgLevelPerLevel = 0.005
    static let avgLevelBonusCap = 0.25
    /// A type synergy scales up with the average level of the members forming it.
    static let synergyPerLevel = 0.01
    static let synergyLevelCap = 0.50

    static func category(for type: String) -> TeamBuffCategory? {
        if type == "normal" { return .versatility }
        if keyboardTypes.contains(type) { return .keyboard }
        if commitTypes.contains(type) { return .commit }
        if sharedTypes.contains(type) { return .shared }
        if encounterTypes.contains(type) { return .encounter }
        return nil
    }

    /// Types with 2+ members, with their category and member count — for the UI.
    static func synergies(team: [TeamMemberSnapshot]) -> [TeamSynergy] {
        typeCounts(team)
            .filter { $0.value >= 2 }
            .compactMap { type, count in
                guard let category = category(for: type) else { return nil }
                return TeamSynergy(type: type, category: category, count: count)
            }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.type < $1.type }
    }

    static func compute(team: [TeamMemberSnapshot]) -> TeamBonus {
        guard !team.isEmpty else { return .none }

        let count = Double(team.count)
        let totalLevel = Double(team.reduce(0) { $0 + max(1, $1.level) })
        let avgLevel = totalLevel / count
        // Team level now matters: a perceptible, capped bonus (replaces the old tiny term).
        let sizeLevel = 0.02 * count + min(avgLevelBonusCap, avgLevelPerLevel * avgLevel)
        let hasLegendary = team.contains { $0.isLegendary }
        let fullTeam = team.count >= maxTeamSize
        let distinctTypes = Set(team.flatMap { $0.types }).count
        let diverse = distinctTypes >= diversityTypeThreshold

        // Global factor folds in the legendary amp and the full-squad bonus.
        let globalFactor = (hasLegendary ? legendaryBoost : 1.0) * (fullTeam ? fullTeamFactor : 1.0)

        let counts = typeCounts(team)
        let levelsByType = typeLevels(team)
        func avgLevelOf(_ type: String) -> Double {
            let ls = levelsByType[type] ?? []
            return ls.isEmpty ? 1 : Double(ls.reduce(0, +)) / Double(ls.count)
        }
        // A synergy of 2+ scales with those members' average level.
        func strength(_ type: String) -> Double {
            guard let c = counts[type], c >= 2 else { return 0 }
            let base = c >= 3 ? trioStrength : 1.0
            let levelFactor = 1 + min(synergyLevelCap, synergyPerLevel * avgLevelOf(type))
            return base * levelFactor
        }
        func totalStrength(_ types: Set<String>) -> Double { types.reduce(0) { $0 + strength($1) } }

        let keyboardStrength = totalStrength(keyboardTypes)
        let commitStrength = totalStrength(commitTypes)
        let sharedStrength = totalStrength(sharedTypes)
        let encounterStrength = totalStrength(encounterTypes)
        let dragonStrength = strength("dragon")
        let iceStrength = strength("ice")
        let shinyStrength = totalStrength(shinyTypes)
        let steelStrength = strength("steel")
        let bugStrength = strength("bug")
        let groundStrength = strength("ground")
        let normalStrength = strength("normal")           // versatility, spread over all
        let fairyActivated = (counts["fairy"] ?? 0) >= 2
        let fightingActivated = (counts["fighting"] ?? 0) >= 2
        let poisonActivated = (counts["poison"] ?? 0) >= 2
        let rockGroundActivated = (counts["rock"] ?? 0) >= 2 || groundStrength > 0

        let diversity = diverse ? diversityBonus : 0
        let versatility = normalPerPair * normalStrength

        let keyboardDelta = (sizeLevel + keyboardPerPair * keyboardStrength + versatility + diversity) * globalFactor
        let commitDelta = (sizeLevel + commitPerPair * commitStrength + versatility + diversity) * globalFactor
        let sharedDelta = (baseSharedFraction + sharedPerPair * sharedStrength
                           + bugPerPair * bugStrength + 0.5 * versatility) * globalFactor
        let encounterDelta = (0.02 * count + encounterPerPair * encounterStrength
                              + groundPerPair * groundStrength + 0.5 * versatility) * globalFactor

        return TeamBonus(
            keyboardMultiplier: min(maxKeyboardMultiplier, 1.0 + keyboardDelta),
            commitMultiplier: min(maxXPMultiplier, 1.0 + commitDelta),
            sharedXPFraction: min(maxSharedFraction, sharedDelta),
            encounterRateBonus: encounterDelta,
            allXPMultiplier: 1.0 + (dragonPerPair * dragonStrength) * globalFactor,
            shinyLuckBonus: min(maxShinyLuck, (shinyPerPair * shinyStrength) * globalFactor),
            captureBonus: min(maxCaptureBonus, (capturePerPair * steelStrength) * globalFactor),
            expeditionSpeedup: min(maxExpeditionSpeedup, (icePerPair * iceStrength) * globalFactor),
            captureAttemptsBonus: fairyActivated ? 1 : 0,
            preservesBuffer: rockGroundActivated,
            comboEnabled: fightingActivated,
            trickleEnabled: poisonActivated,
            legendaryBoosted: hasLegendary,
            fullTeam: fullTeam,
            diverse: diverse
        )
    }

    /// Count of members carrying each type (dual-type members count for both).
    private static func typeCounts(_ team: [TeamMemberSnapshot]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for member in team {
            for type in Set(member.types) { counts[type, default: 0] += 1 }
        }
        return counts
    }

    /// Levels of the members carrying each type (for level-scaled synergies).
    private static func typeLevels(_ team: [TeamMemberSnapshot]) -> [String: [Int]] {
        var levels: [String: [Int]] = [:]
        for member in team {
            for type in Set(member.types) { levels[type, default: []].append(max(1, member.level)) }
        }
        return levels
    }
}
