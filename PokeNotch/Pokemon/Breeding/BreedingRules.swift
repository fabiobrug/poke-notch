//
//  BreedingRules.swift
//  PokeNotch
//
//  Eggs, the productivity way: an egg's "steps" are keystrokes. Eggs come from
//  trainers you beat, 7-day streaks and the Battle Tower, and hatch after their
//  egg cycles × 128 characters (20 cycles = 2,560 characters).
//  Pure value logic — unit tested.
//

import Foundation

nonisolated enum BreedingRules {
    static let charactersPerCycle = 128
    static let maxEggs = 3
    /// Every egg hatches like a typical species.
    static let mysteryEggCycles = 20
    /// Shiny odds are divided by this for eggs.
    static let eggShinyBoost = 2

    static func stepsToHatch(eggCycles: Int) -> Int { max(5, eggCycles) * charactersPerCycle }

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
