//
//  StarterEggs.swift
//  PokeNotch
//
//  All eight badges of a region: its Professor gives you an Egg with one of that
//  region's three starters (you pick which), once per region. It's an Egg like any
//  other: it takes a place in your party's Eggs and hatches as you type.
//

import Combine
import Foundation

nonisolated enum StarterEggs {
    static func generation(of region: GymRegion) -> Int {
        switch region {
        case .kanto: 1
        case .johto: 2
        case .hoenn: 3
        case .sinnoh: 4
        case .unova: 5
        case .kalos: 6
        case .galar: 8   // Alola (7) has no gyms
        case .paldea: 9
        }
    }

    /// The region's three starters.
    static func options(_ region: GymRegion) -> [StarterOption] {
        StarterCatalog.trios.filter { $0.generation == generation(of: region) }
    }

    /// Grass, fire or water (every trio comes in that order).
    static func type(of starter: StarterOption) -> String {
        let trio = StarterCatalog.trios.filter { $0.generation == starter.generation }
        return ["grass", "fire", "water"][min(2, trio.firstIndex(of: starter) ?? 0)]
    }

    static func professor(_ region: GymRegion) -> String {
        PokedexRegion(rawValue: region.rawValue)?.professor ?? "The Professor"
    }

    /// Eight badges and not given yet.
    static func isWaiting(_ region: GymRegion, badges: Set<String>, given: Set<String>) -> Bool {
        !given.contains(region.rawValue) && LeagueRules.isUnlocked(region, badges: badges)
    }

    /// Where the Egg sits in the Gyms tab (gyms and Leagues have their own ids).
    static func id(_ region: GymRegion) -> String { "egg-\(region.rawValue)" }
    static func region(id: String) -> GymRegion? { GymRegion.allCases.first { self.id($0) == id } }
}

extension GameStore {
    /// This region's Professor has an Egg for you.
    func starterEggWaiting(_ region: GymRegion) -> Bool {
        StarterEggs.isWaiting(region, badges: badges, given: extras.state.starterEggs)
    }

    /// Why you can't take it right now (nil = you can).
    var starterEggBlockReason: String? {
        canCarryAnotherEgg ? nil : "You're carrying \(BreedingRules.maxEggs) Eggs. Hatch one first."
    }

    /// The first Egg you could take now.
    var nextStarterEgg: GymRegion? {
        guard starterEggBlockReason == nil else { return nil }
        return GymRegion.allCases.first(where: starterEggWaiting)
    }

    /// Takes the region's Egg with the starter you picked. False if you can't.
    @discardableResult
    func takeStarterEgg(_ region: GymRegion, _ starter: StarterOption) -> Bool {
        guard starterEggWaiting(region), StarterEggs.options(region).contains(starter),
              giveEgg(species: starter.speciesID, origin: "starter") else { return false }
        extras.update { $0.starterEggs.insert(region.rawValue) }
        announce("\(StarterEggs.professor(region)) gave you an Egg! \(starter.name) will hatch from it.", icon: "gift.fill")
        objectWillChange.send()
        return true
    }
}
