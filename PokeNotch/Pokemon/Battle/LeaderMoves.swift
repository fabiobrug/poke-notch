//
//  LeaderMoves.swift
//  PokeNotch
//
//  The move each Gym Leader gives you with their badge. It's yours for good: teach it
//  any time, to as many Pokémon as you like, as long as they can learn it in the games.
//  It's the leader's own move from the games when that's an attack (Brock's Rock Tomb);
//  otherwise an attack of their type. All different, so every badge brings a new one.
//  Pure; unit tested.
//

import Foundation

nonisolated enum LeaderMoves {
    /// Gym id → move.
    static let byGym: [String: String] = [
        // Kanto
        "kanto-brock": "rock-tomb", "kanto-misty": "water-pulse", "kanto-lt-surge": "shock-wave",
        "kanto-erika": "giga-drain", "kanto-koga": "sludge-bomb", "kanto-sabrina": "psychic",
        "kanto-blaine": "fire-blast", "kanto-giovanni": "earthquake",
        // Johto
        "johto-falkner": "pluck", "johto-bugsy": "u-turn", "johto-whitney": "body-slam",
        "johto-morty": "shadow-ball", "johto-chuck": "dynamic-punch", "johto-jasmine": "iron-tail",
        "johto-pryce": "icy-wind", "johto-clair": "dragon-pulse",
        // Hoenn
        "hoenn-roxanne": "rock-slide", "hoenn-brawly": "brick-break", "hoenn-wattson": "thunder",
        "hoenn-flannery": "overheat", "hoenn-norman": "facade", "hoenn-winona": "aerial-ace",
        "hoenn-tate-and-liza": "psyshock", "hoenn-juan": "waterfall",
        // Sinnoh
        "sinnoh-roark": "ancient-power", "sinnoh-gardenia": "energy-ball", "sinnoh-fantina": "shadow-claw",
        "sinnoh-maylene": "drain-punch", "sinnoh-crasher-wake": "brine", "sinnoh-byron": "flash-cannon",
        "sinnoh-candice": "avalanche", "sinnoh-volkner": "charge-beam",
        // Unova
        "unova-cilan": "seed-bomb", "unova-lenora": "hyper-voice", "unova-burgh": "struggle-bug",
        "unova-elesa": "volt-switch", "unova-clay": "bulldoze", "unova-skyla": "acrobatics",
        "unova-brycen": "frost-breath", "unova-drayden": "dragon-tail",
        // Kalos
        "kalos-viola": "x-scissor", "kalos-grant": "stone-edge", "kalos-korrina": "power-up-punch",
        "kalos-ramos": "solar-beam", "kalos-clemont": "thunderbolt", "kalos-valerie": "dazzling-gleam",
        "kalos-olympia": "zen-headbutt", "kalos-wulfric": "ice-beam",
        // Galar
        "galar-milo": "magical-leaf", "galar-nessa": "liquidation", "galar-kabu": "flamethrower",
        "galar-bea": "revenge", "galar-opal": "draining-kiss", "galar-gordie": "power-gem",
        "galar-piers": "snarl", "galar-raihan": "breaking-swipe",
        // Paldea
        "paldea-katy": "pounce", "paldea-brassius": "leaf-storm", "paldea-iono": "wild-charge",
        "paldea-kofu": "surf", "paldea-larry": "giga-impact", "paldea-ryme": "hex",
        "paldea-tulip": "expanding-force", "paldea-grusha": "ice-spinner",
    ]

    /// Every move a leader gives.
    static let all: Set<String> = Set(byGym.values)

    static func move(of gym: Gym) -> BattleMove? { byGym[gym.id].flatMap(MoveCatalog.move) }

    /// Who gave you this move.
    static func gym(for move: String) -> Gym? { gymByMove[move].flatMap(GymCatalog.gym) }
    private static let gymByMove: [String: String] = Dictionary(byGym.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a })

    static func isEarned(_ move: String, badges: Set<String>) -> Bool {
        gymByMove[move].map(badges.contains) ?? false
    }

    /// The moves your badges have earned, in badge order.
    static func earned(badges: Set<String>) -> [BattleMove] {
        GymCatalog.all.filter { badges.contains($0.id) }.compactMap(move)
    }

    /// What your badges let you teach a Pokémon: earned moves it can learn in the games
    /// (`teachable`) and hasn't learned by itself yet.
    static func lessons(badges: Set<String>, teachable: [String], learned: [BattleMove]) -> [BattleMove] {
        let can = Set(teachable), known = Set(learned.map(\.id))
        return earned(badges: badges).filter { can.contains($0.id) && !known.contains($0.id) }
    }
}
