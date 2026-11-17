//
//  BreedingRules.swift
//  PokeNotch
//
//  Day Care and eggs, the productivity way: an egg's "steps" are keystrokes.
//  Leave two compatible Pokémon (shared PokéAPI egg group, or Ditto) at the Day
//  Care and, as you type, they find an Egg. Eggs hatch after their species' egg
//  cycles × 128 characters (Charmander: 20 cycles = 2,560 characters).
//  Pure value logic — unit tested.
//

import Foundation

nonisolated struct DayCareCompatibility: Sendable, Equatable {
    let compatible: Bool
    /// Species the egg hatches into (base of the evolution chain).
    let eggSpeciesID: Int?
    /// Egg cycles of that species (PokéAPI hatch_counter).
    let eggCycles: Int
    /// Characters typed per egg (lower when they get along better).
    let charactersPerEgg: Int
    /// The Day Care lady's words.
    let message: String
}

nonisolated enum BreedingRules {
    static let charactersPerCycle = 128
    static let maxEggs = 3
    static let sameSpeciesCharacters = 2_000
    static let sameGroupCharacters = 3_000
    static let dittoCharacters = 4_000
    /// Day Care residents gain 1 XP per this many characters you type.
    static let dayCareCharactersPerXP = 50
    /// Mystery Eggs (streak rewards) hatch like a typical species.
    static let mysteryEggCycles = 20
    /// Shiny odds are divided by this for Day Care eggs.
    static let eggShinyBoost = 2

    static let noEggsGroup = "no-eggs"
    static let dittoGroup = "ditto"

    static func stepsToHatch(eggCycles: Int) -> Int { max(5, eggCycles) * charactersPerCycle }

    static func pairing(_ a: SpeciesBreedInfo, _ b: SpeciesBreedInfo) -> DayCareCompatibility {
        let refuse = DayCareCompatibility(compatible: false, eggSpeciesID: nil, eggCycles: 0, charactersPerEgg: 0,
                                          message: "The two prefer to play with other Pokémon than each other.")
        let aGroups = Set(a.eggGroups), bGroups = Set(b.eggGroups)
        if aGroups.contains(noEggsGroup) || bGroups.contains(noEggsGroup) || a.isLegendary || b.isLegendary {
            return refuse
        }
        let aDitto = aGroups.contains(dittoGroup), bDitto = bGroups.contains(dittoGroup)
        if aDitto && bDitto { return refuse }
        if aDitto || bDitto {
            let parent = aDitto ? b : a
            return DayCareCompatibility(compatible: true, eggSpeciesID: parent.baseSpeciesID, eggCycles: parent.eggCycles,
                                        charactersPerEgg: dittoCharacters,
                                        message: "The two don't really seem to like each other very much.")
        }
        guard !aGroups.isDisjoint(with: bGroups) else { return refuse }
        // The first Pokémon left at the Day Care decides what hatches.
        if a.baseSpeciesID == b.baseSpeciesID {
            return DayCareCompatibility(compatible: true, eggSpeciesID: a.baseSpeciesID, eggCycles: a.eggCycles,
                                        charactersPerEgg: sameSpeciesCharacters,
                                        message: "The two seem to get along very well.")
        }
        return DayCareCompatibility(compatible: true, eggSpeciesID: a.baseSpeciesID, eggCycles: a.eggCycles,
                                    charactersPerEgg: sameGroupCharacters, message: "The two seem to get along.")
    }

    /// Every 7th day of a streak delivers a Mystery Egg.
    static func streakGivesEgg(streak: Int) -> Bool { streak > 0 && streak % 7 == 0 }

    /// Adds typed characters to every egg (and returns the ones that just became ready).
    static func advance(_ eggs: inout [Egg], characters: Int) -> [Egg] {
        guard characters > 0 else { return [] }
        var hatched: [Egg] = []
        for i in eggs.indices {
            let wasReady = eggs[i].isReady
            eggs[i].steps = min(eggs[i].stepsNeeded, eggs[i].steps + characters)
            if !wasReady, eggs[i].isReady { hatched.append(eggs[i]) }
        }
        return hatched
    }

    /// The egg's state in the games' words.
    static func eggMood(_ egg: Egg) -> String {
        switch egg.progress {
        case ..<0.34: "It looks like this Egg will take a long time to hatch."
        case ..<0.67: "What will hatch from this? It doesn't seem close to hatching."
        case ..<1: "It moves around inside sometimes. It must be close to hatching."
        default: "Sounds can be heard coming from inside! It will hatch soon!"
        }
    }
}
