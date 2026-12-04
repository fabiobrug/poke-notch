//
//  PokemonPool.swift
//  PokeNotch
//
//  Chooses which wild Pokémon can appear. Base/default species only (national dex
//  ids stay within generation ranges, so alt forms / megas / gigantamax — all id
//  >= 10000 — are naturally excluded). Legendaries/mythicals are "very rare"; the
//  rest is drawn among the species that can be met at the encounter's level, with
//  the rare lines less often (see WildLevels).
//
//  Pure value logic (deterministic given the random rolls) — unit tested.
//

import Foundation

nonisolated struct PokemonPool: Sendable {
    /// Last national-dex id of each generation (index = generation - 1).
    static let generationLastID: [Int] = [151, 251, 386, 493, 649, 721, 809, 905, 1025]

    /// Curated legendary / mythical ids. Not exhaustive, but enough to make them
    /// feel rare. Only ids within the active generations are used.
    static let legendaryIDs: Set<Int> = [
        144, 145, 146, 150, 151,                                    // Gen I
        243, 244, 245, 249, 250, 251,                                // Gen II
        377, 378, 379, 380, 381, 382, 383, 384, 385, 386,            // Gen III
        480, 481, 482, 483, 484, 485, 486, 487, 488, 489, 490, 491, 492, 493, // Gen IV
        494, 638, 639, 640, 641, 642, 643, 644, 645, 646, 647, 648, 649,       // Gen V
        716, 717, 718, 719, 720, 721,                                // Gen VI
        772, 773, 785, 786, 787, 788, 789, 790, 791, 792, 800, 801, 802, 807, 808, 809, // Gen VII
        888, 889, 890, 891, 892, 893, 894, 895, 896, 897, 898, 905,  // Gen VIII
        1001, 1002, 1003, 1004, 1007, 1008, 1009, 1010, 1014, 1015, 1016, 1017,
        1020, 1021, 1022, 1023, 1024, 1025,                          // Gen IX
    ]

    let maxGeneration: Int
    let allowed: [Int]
    let legendary: [Int]

    /// Probability a normal spawn draws from the legendary bucket — a fun 3% surprise
    /// on top of the guaranteed legendary benchmarks (see EncounterService).
    var legendaryChance: Double = 0.03

    /// Highest National Dex number included in this pool.
    var lastSpeciesID: Int { PokemonPool.generationLastID[maxGeneration - 1] }

    init(maxGeneration: Int, legendaryIDs: Set<Int> = PokemonPool.legendaryIDs) {
        let clamped = min(max(maxGeneration, 1), PokemonPool.generationLastID.count)
        let lastID = PokemonPool.generationLastID[clamped - 1]
        let range = Array(1...lastID)
        self.maxGeneration = clamped
        self.legendary = range.filter { legendaryIDs.contains($0) }
        self.allowed = range.filter { !legendaryIDs.contains($0) }
    }

    /// Picks a species id. `rarityRoll` and `indexRoll` are in [0, 1).
    func pick(rarityRoll: Double, indexRoll: Double) -> Int {
        if rarityRoll < legendaryChance, !legendary.isEmpty {
            return legendary[index(indexRoll, count: legendary.count)]
        }
        guard !allowed.isEmpty else { return 1 }
        return allowed[index(indexRoll, count: allowed.count)]
    }

    /// Picks a legendary/mythical species from the active generations (for benchmarks).
    func pickLegendary(indexRoll: Double) -> Int? {
        guard !legendary.isEmpty else { return nil }
        return legendary[index(indexRoll, count: legendary.count)]
    }

    /// A non-legendary species that can be met at `level` (rare lines less often).
    /// `roll` is in [0, 1).
    func pick(level: Int, roll: Double) -> Int {
        WildLevels.pick(from: allowed, level: level, roll: roll) ?? allowed.first ?? 1
    }

    /// A legendary that can be met at `level` (Cosmoem before Solgaleo); any of
    /// them when none fits. Nil when the generations you play have none.
    func pickLegendary(level: Int, indexRoll: Double) -> Int? {
        let fitting = legendary.filter { WildLevels.fits($0, level: level) }
        let list = fitting.isEmpty ? legendary : fitting
        guard !list.isEmpty else { return nil }
        return list[index(indexRoll, count: list.count)]
    }

    private func index(_ roll: Double, count: Int) -> Int {
        min(max(Int(roll * Double(count)), 0), count - 1)
    }
}
