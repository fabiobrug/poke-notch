//
//  PokedexRules.swift
//  PokeNotch
//
//  Regional Pokédexes (National Dex ranges), seen/caught progress and the
//  Professor's completion rewards. Legendaries and mythicals are shown but not
//  required for a region's Diploma, like the games.
//  Pure value logic — unit tested.
//

import Foundation

nonisolated enum PokedexRegion: String, CaseIterable, Sendable, Identifiable {
    case kanto, johto, hoenn, sinnoh, unova, kalos, alola, galar, paldea

    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    var range: ClosedRange<Int> {
        switch self {
        case .kanto: 1...151
        case .johto: 152...251
        case .hoenn: 252...386
        case .sinnoh: 387...493
        case .unova: 494...649
        case .kalos: 650...721
        case .alola: 722...809
        case .galar: 810...905
        case .paldea: 906...1025
        }
    }

    var professor: String {
        switch self {
        case .kanto: "Professor Oak"
        case .johto: "Professor Elm"
        case .hoenn: "Professor Birch"
        case .sinnoh: "Professor Rowan"
        case .unova: "Professor Juniper"
        case .kalos: "Professor Sycamore"
        case .alola: "Professor Kukui"
        case .galar: "Professor Magnolia"
        case .paldea: "Professor Sada"
        }
    }

    static func region(of speciesID: Int) -> PokedexRegion? {
        allCases.first { $0.range.contains(speciesID) }
    }
}

nonisolated struct PokedexProgress: Sendable, Equatable {
    let region: PokedexRegion
    let seen: Int
    let caught: Int
    let total: Int
    /// Caught among the species required for the Diploma.
    let requiredCaught: Int
    let required: Int

    var fraction: Double { Double(requiredCaught) / Double(max(1, required)) }
    var isComplete: Bool { requiredCaught >= required }
}

nonisolated enum PokedexRules {
    /// Completion milestones (% of required species) and their Candy.
    static let milestones: [(percent: Int, candy: Int)] = [(25, 5), (50, 10), (75, 20), (100, 50)]

    static func required(_ region: PokedexRegion, legendaries: Set<Int> = PokemonPool.legendaryIDs) -> [Int] {
        region.range.filter { !legendaries.contains($0) }
    }

    static func progress(_ region: PokedexRegion, seen: Set<Int>, caught: Set<Int>,
                         legendaries: Set<Int> = PokemonPool.legendaryIDs) -> PokedexProgress {
        let range = region.range
        let required = required(region, legendaries: legendaries)
        return PokedexProgress(
            region: region,
            seen: seen.union(caught).filter { range.contains($0) }.count,
            caught: caught.filter { range.contains($0) }.count,
            total: range.count,
            requiredCaught: required.filter { caught.contains($0) }.count,
            required: required.count)
    }

    static func rewardKey(_ region: PokedexRegion, percent: Int) -> String { "\(region.rawValue)-\(percent)" }

    /// Milestones reached but not yet paid.
    static func newRewards(_ progress: PokedexProgress, paid: Set<String>) -> [(key: String, percent: Int, candy: Int)] {
        milestones.compactMap { milestone in
            let key = rewardKey(progress.region, percent: milestone.percent)
            guard !paid.contains(key),
                  progress.requiredCaught * 100 >= milestone.percent * progress.required else { return nil }
            return (key, milestone.percent, milestone.candy)
        }
    }
}
