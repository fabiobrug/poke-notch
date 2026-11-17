//
//  LeagueCatalog.swift
//  PokeNotch
//
//  The Pokémon League of every region: the Elite Four and the Champion (Galar has
//  the Champion Cup instead). Unlocked by earning all eight of the region's badges;
//  a run is back-to-back battles and your team is NOT healed between them, like the
//  games. Pure data + rules; unit tested.
//

import Foundation

nonisolated struct LeagueMember: Sendable, Equatable {
    let name: String
    let type: String
    let roster: [Int]
}

nonisolated struct League: Sendable, Identifiable, Equatable {
    let region: GymRegion
    let name: String
    /// Challengers in order; the last one is the Champion.
    let members: [LeagueMember]

    var id: String { "league-" + region.rawValue }
    var champion: LeagueMember { members[members.count - 1] }
    var finalStage: Int { members.count - 1 }

    func title(at stage: Int) -> String {
        if stage == finalStage { return "Champion" }
        return region == .galar ? "Finalist" : "Elite Four"
    }

    /// Levels climb from just above the region's toughest gym; capped at 100.
    func level(at stage: Int) -> Int {
        let base = (GymCatalog.gyms(in: region).map(\.level).max() ?? 50) + 2
        let bump = stage == finalStage ? 2 * max(0, stage - 1) + 3 : 2 * stage
        return min(100, base + bump)
    }

    /// The member as a battle opponent.
    func opponent(at stage: Int) -> Gym {
        let member = members[stage]
        return Gym(region: region, leader: member.name, type: member.type, badge: "", aceLevel: 0,
                   roster: member.roster, title: title(at: stage), fixedLevel: level(at: stage))
    }
}

nonisolated enum LeagueCatalog {
    private static func m(_ name: String, _ type: String, _ roster: [Int]) -> LeagueMember {
        LeagueMember(name: name, type: type, roster: roster)
    }

    static let all: [League] = [
        League(region: .kanto, name: "Indigo Plateau", members: [
            m("Lorelei", "ice", [87, 91, 80, 124, 131]),
            m("Bruno", "fighting", [95, 107, 106, 68]),
            m("Agatha", "ghost", [94, 42, 93, 24]),
            m("Lance", "dragon", [130, 148, 142, 149]),
            m("Blue", "normal", [18, 65, 112, 59, 103, 9]),
        ]),
        League(region: .johto, name: "Indigo Plateau", members: [
            m("Will", "psychic", [178, 124, 103, 80]),
            m("Koga", "poison", [168, 49, 205, 89, 169]),
            m("Bruno", "fighting", [237, 107, 106, 95, 68]),
            m("Karen", "dark", [197, 45, 94, 198, 229]),
            m("Lance", "dragon", [130, 149, 142, 6]),
        ]),
        League(region: .hoenn, name: "Ever Grande City", members: [
            m("Sidney", "dark", [262, 275, 332, 342, 359]),
            m("Phoebe", "ghost", [356, 354, 302]),
            m("Glacia", "ice", [364, 362, 365]),
            m("Drake", "dragon", [372, 334, 230, 330, 373]),
            m("Wallace", "water", [321, 73, 272, 340, 130, 350]),
        ]),
        League(region: .sinnoh, name: "Pokémon League", members: [
            m("Aaron", "bug", [269, 267, 416, 214, 452]),
            m("Bertha", "ground", [340, 472, 450, 76, 464]),
            m("Flint", "fire", [229, 136, 78, 392, 467]),
            m("Lucian", "psychic", [122, 196, 437, 65, 475]),
            m("Cynthia", "dragon", [442, 407, 468, 448, 350, 445]),
        ]),
        League(region: .unova, name: "Pokémon League", members: [
            m("Shauntal", "ghost", [563, 593, 623, 609]),
            m("Grimsley", "dark", [560, 510, 553, 625]),
            m("Caitlin", "psychic", [579, 518, 561, 576]),
            m("Marshal", "fighting", [538, 539, 534, 620]),
            m("Iris", "dragon", [635, 621, 306, 567, 131, 612]),
        ]),
        League(region: .kalos, name: "Pokémon League", members: [
            m("Malva", "fire", [668, 324, 609, 663]),
            m("Siebold", "water", [693, 130, 121, 689]),
            m("Wikstrom", "steel", [707, 476, 212, 681]),
            m("Drasna", "dragon", [691, 621, 334, 715]),
            m("Diantha", "fairy", [701, 697, 699, 711, 706, 282]),
        ]),
        League(region: .galar, name: "Champion Cup", members: [
            m("Marnie", "dark", [510, 454, 560, 877, 861]),
            m("Hop", "normal", [832, 871, 823, 143, 818]),
            m("Bede", "fairy", [303, 282, 858]),
            m("Leon", "fire", [681, 887, 612, 537, 866, 6]),
        ]),
        League(region: .paldea, name: "Pokémon League", members: [
            m("Rika", "ground", [340, 323, 232, 51, 980]),
            m("Poppy", "steel", [879, 462, 437, 823, 959]),
            m("Larry", "flying", [357, 741, 334, 398, 973]),
            m("Hassel", "dragon", [715, 612, 691, 841, 998]),
            m("Geeta", "dark", [956, 673, 976, 713, 983, 970]),
        ]),
    ]

    static func league(for region: GymRegion) -> League? { all.first { $0.region == region } }
    static func league(id: String) -> League? { all.first { $0.id == id } }
}

/// A League challenge in progress (persisted).
nonisolated struct LeagueRun: Codable, Sendable, Equatable {
    var region: String
    var stage: Int
    /// Team HP carried between battles, as a fraction of max HP, by Pokémon id.
    var carriedHP: [String: Double] = [:]
}

/// A Hall of Fame induction.
nonisolated struct HallOfFameEntry: Codable, Sendable, Equatable {
    var region: String
    var date: Date
    var team: [String]
    /// Ids of the inducted Pokémon (they earn the Champion Ribbon).
    var memberIDs: [String]? = nil
}

nonisolated enum LeagueRules {
    /// Energy to start a run (continuing it is free).
    static let entryCost = 3
    static let championCandy = 30
    static let defenseCandy = 10

    /// League Pokémon are fully trained: Elite Four +10% stats, Champion +20%.
    static func training(isChampion: Bool) -> Double { isChampion ? 0.20 : 0.10 }
    /// They also play better: the Champion always picks its best move.
    static func variety(isChampion: Bool) -> Double { isChampion ? 0 : 0.12 }

    /// Each region's cover legendary: it appears to challenge a new Champion.
    static func prizeLegendary(_ region: GymRegion) -> Int {
        switch region {
        case .kanto: 150      // Mewtwo
        case .johto: 250      // Ho-Oh
        case .hoenn: 384      // Rayquaza
        case .sinnoh: 487     // Giratina
        case .unova: 644      // Zekrom
        case .kalos: 716      // Xerneas
        case .galar: 888      // Zacian
        case .paldea: 1007    // Koraidon
        }
    }

    static func entranceLines(member: LeagueMember, title: String, region: GymRegion) -> [String] {
        if title == "Champion" {
            return ["The doors to the Champion's room open…",
                    "\(member.name): So you've beaten the \(region == .galar ? "Champion Cup" : "Elite Four"). I've been waiting for you.",
                    "\(member.name): I am the \(region.name) Champion. Show me everything you've got!"]
        }
        return ["\(member.name): Welcome to the Pokémon League. I am \(member.name) of the \(title)!"]
    }

    static func isUnlocked(_ region: GymRegion, badges: Set<String>) -> Bool {
        GymCatalog.gyms(in: region).allSatisfy { badges.contains($0.id) }
    }

    static func memberXP(level: Int) -> Int { level * 6 }
    static func championXP(level: Int) -> Int { level * 12 }

    /// Applies carried HP (fractions) to fresh combatants and drops fainted ones.
    static func applyCarriedHP(_ team: [Combatant], carried: [String: Double]) -> [Combatant] {
        team.compactMap { mon in
            guard let fraction = carried[mon.id] else { return mon }
            guard fraction > 0 else { return nil }
            var copy = mon
            copy.hp = max(1, Int((fraction * Double(mon.stats.maxHP)).rounded()))
            return copy
        }
    }
}
