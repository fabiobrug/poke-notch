//
//  BattleTower.swift
//  PokeNotch
//
//  Post-Champion endgame: the Battle Tower. Flat rules (every Pokémon fights at
//  Lv. 50, so it's about types and moves, not grinding), 3-on-3, seven battles per
//  set; the 7th is the Tower Tycoon, who brings a Mega Evolution. Win streaks pay
//  Candy, Mega Stones, Mystery Eggs and — at 49 — a guaranteed shiny.
//  Pure value logic — unit tested.
//

import Foundation

nonisolated struct TowerOpponent: Sendable, Equatable {
    let trainerClass: String
    let name: String
    let roster: [Int]
    let isTycoon: Bool
    /// Extra stat training (grows with the streak).
    let training: Double
    /// How often it picks its second-best move.
    let variety: Double
    /// Index in `roster` of the Pokémon that Mega Evolves (Tycoon only).
    let megaIndex: Int?
}

nonisolated enum TowerReward: Sendable, Equatable {
    case megaStone, mysteryEgg, shinyEncounter
}

nonisolated enum TowerRules {
    static let flatLevel = 50
    static let battlesPerSet = 7
    static let teamSize = 3
    static let energyCost = 1

    static func isUnlocked(champions: Set<String>) -> Bool { !champions.isEmpty }

    /// Strong, fully evolved, non-legendary Pokémon from every generation.
    static let pool: [Int] = [
        3, 6, 9, 31, 34, 36, 38, 59, 62, 65, 68, 71, 76, 80, 91, 94, 97, 103, 105, 112, 115, 121, 123, 127,
        128, 130, 131, 134, 135, 136, 139, 141, 142, 143, 149, 154, 157, 160, 169, 181, 186, 196, 197, 199,
        205, 208, 212, 214, 217, 227, 229, 230, 232, 241, 242, 248, 254, 257, 260, 272, 275, 282, 286, 289,
        295, 297, 306, 310, 319, 323, 330, 334, 340, 344, 350, 354, 359, 362, 365, 373, 376, 389, 392, 395,
        398, 407, 409, 411, 424, 426, 430, 437, 442, 445, 448, 454, 460, 461, 462, 463, 464, 465, 466, 467,
        468, 469, 470, 471, 472, 473, 474, 475, 476, 477, 478, 479, 497, 500, 503, 530, 534, 537, 553, 555,
        560, 563, 567, 571, 576, 579, 584, 589, 591, 596, 598, 601, 604, 609, 612, 614, 620, 623, 625, 628,
        630, 635, 637, 652, 655, 658, 663, 666, 668, 671, 675, 681, 683, 687, 689, 691, 693, 695, 697, 699,
        700, 701, 706, 707, 709, 711, 713, 715, 724, 727, 730, 733, 738, 745, 748, 750, 752, 754, 758, 763,
        768, 776, 778, 780, 784, 812, 815, 818, 823, 834, 839, 842, 845, 849, 851, 855, 858, 861, 862, 866,
        869, 873, 875, 877, 879, 884, 887, 902, 908, 911, 914, 923, 925, 934, 937, 939, 942, 952, 956, 959,
        964, 965, 968, 970, 977, 980, 983, 998,
    ]

    /// Fully evolved species with a Mega form (the Tycoon's ace).
    static let megaAces: [Int] = [3, 6, 9, 65, 94, 115, 130, 142, 181, 212, 214, 229, 248, 254, 257, 260,
                                  282, 306, 310, 334, 359, 373, 376, 445, 448, 460, 475]

    static let classes = ["Ace Trainer", "Veteran", "Black Belt", "Battle Girl", "Psychic", "Dragon Tamer",
                          "Gentleman", "Lady", "Scientist", "Hiker", "Swimmer", "Expert", "Pokémon Ranger"]

    /// The Showdown trainer sprite for a Tower opponent (Palmer for the Tycoon).
    static func sprite(for opponent: TowerOpponent) -> String {
        if opponent.isTycoon { return "palmer" }
        switch opponent.trainerClass {
        case "Ace Trainer": return "acetrainer-gen4dp"
        case "Veteran", "Expert": return "veteran-gen4"
        case "Black Belt": return "blackbelt-gen4"
        case "Battle Girl": return "battlegirl-gen4"
        case "Psychic": return "psychic-gen4"
        case "Dragon Tamer": return "dragontamer-gen3"
        case "Gentleman": return "gentleman-gen4"
        case "Lady": return "lady-gen4"
        case "Scientist": return "scientist-gen4"
        case "Hiker": return "hiker-gen4"
        case "Swimmer": return "swimmer-gen4"
        case "Pokémon Ranger": return "pokemonranger-gen4"
        default: return "acetrainer-gen4dp"
        }
    }
    static let names = ["Sofia", "Mateus", "Lia", "Arthur", "Clara", "Davi", "Helena", "Bento", "Alice", "Theo",
                        "Iris", "Rafael", "Nina", "Caio", "Lara", "Joel", "Maya", "Otto", "Vera", "Enzo"]

    /// The opponent waiting at `streak` (0-based battle number in the run). Stable
    /// for a given streak + seed so the preview matches the fight.
    static func opponent(streak: Int, seed: UInt64) -> TowerOpponent {
        var rng = SeededGenerator(seed: seed &* 2_654_435_761 &+ UInt64(max(0, streak)))
        let isTycoon = (streak + 1) % battlesPerSet == 0
        var roster: [Int] = []
        while roster.count < teamSize {
            let id = pool[Int(rng.next() % UInt64(pool.count))]
            if !roster.contains(id) { roster.append(id) }
        }
        var megaIndex: Int?
        if isTycoon {
            let ace = megaAces[Int(rng.next() % UInt64(megaAces.count))]
            roster.removeAll { $0 == ace }
            roster = Array(roster.prefix(teamSize - 1)) + [ace]
            megaIndex = teamSize - 1
        }
        let training = min(0.3, 0.015 * Double(streak)) + (isTycoon ? 0.1 : 0)
        return TowerOpponent(
            trainerClass: isTycoon ? "Tower Tycoon" : classes[Int(rng.next() % UInt64(classes.count))],
            name: isTycoon ? "Palmer" : names[Int(rng.next() % UInt64(names.count))],
            roster: roster, isTycoon: isTycoon, training: training,
            variety: isTycoon ? 0 : max(0.05, 0.3 - 0.02 * Double(streak)),
            megaIndex: megaIndex)
    }

    static func candy(afterWinStreak streak: Int) -> Int { 1 + streak / battlesPerSet }
    static func xpPerWin() -> Int { flatLevel * 5 }

    /// Milestone rewards for the streak reached after a win.
    static func reward(afterWinStreak streak: Int) -> TowerReward? {
        guard streak > 0 else { return nil }
        if streak % 49 == 0 { return .shinyEncounter }
        if streak % 21 == 0 { return .mysteryEgg }
        if streak % battlesPerSet == 0 { return .megaStone }
        return nil
    }
}
