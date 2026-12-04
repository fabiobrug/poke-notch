//
//  RaidAndGymRules.swift
//  PokeNotch
//
//  Pure rules for Raids (a boss worn down by your real work) and Gyms (18 type
//  gyms fought with battle energy earned by working). No I/O; unit tested.
//

import Foundation

// MARK: - Raids

nonisolated enum RaidStatus: String, Codable, Sendable {
    case active, won, lost
}

nonisolated struct RaidState: Codable, Sendable, Equatable {
    var bossSpeciesID: Int
    var bossName: String
    var bossTypes: [String]
    var bossSpritePath: String?
    var stars: Int
    var maxHP: Int
    var hp: Int
    var startedAt: Date
    var endsAt: Date
    var status: RaidStatus = .active
    /// Commits still needed to break the shield (0 = no shield up).
    var shieldCommitsLeft = 0
    var shieldTriggered = false
    var enraged = false
    var totalDamage = 0
    var captureBalls = 0
    var captureSpawned = false
    /// Mega Raid: the boss is in this Mega form and drops its stone.
    var megaForm: String?
    /// The boss's level (RaidLevels.bossLevel; nil for raids started before levels).
    var bossLevel: Int?

    /// The level the boss is caught at.
    var catchLevel: Int { bossLevel ?? RaidLevels.bossLevel(stars: stars) }

    var hpFraction: Double { Double(max(0, hp)) / Double(max(1, maxHP)) }
    var isShielded: Bool { shieldCommitsLeft > 0 }
    func remaining(now: Date) -> TimeInterval { max(0, endsAt.timeIntervalSince(now)) }
}

/// The result of applying one batch of work to the boss (drives the animations).
nonisolated struct RaidHit: Sendable, Equatable {
    var damage = 0
    var blocked = false
    var shieldRaised = false
    var shieldBroken = false
    var enragedNow = false
    var defeated = false
}

nonisolated enum RaidRules {
    static let duration: TimeInterval = 72 * 3600
    static let damagePerCharacter = 1.0
    static let damagePerCommit = 180.0
    static let enrageKeyboardFactor = 0.5
    static let shieldThreshold = 0.5
    static let enrageThreshold = 0.25

    static func maxHP(stars: Int) -> Int {
        [6_000, 12_000, 22_000, 35_000, 55_000][min(max(stars, 1), 5) - 1]
    }

    static func shieldCommits(stars: Int) -> Int { stars <= 2 ? 1 : (stars <= 4 ? 2 : 3) }

    static func rewardCandy(stars: Int) -> Int { 4 * stars }
    static func rewardTeamXP(stars: Int) -> Int { 120 * stars }

    /// Average (per member) best type effectiveness vs the boss, clamped to 0.5…2.
    static func teamAdvantage(teamTypes: [[String]], bossTypes: [String]) -> Double {
        guard !teamTypes.isEmpty else { return 1 }
        let sum = teamTypes.reduce(0.0) { $0 + TypeChart.bestMove(attackerTypes: $1, defender: bossTypes).multiplier }
        return min(2, max(0.5, sum / Double(teamTypes.count)))
    }

    /// +1% per average team level, capped at +50%.
    static func levelFactor(averageLevel: Int) -> Double { 1 + min(0.5, Double(max(0, averageLevel)) / 100) }

    /// Premier Balls for the catch: 3, plus up to 3 more for finishing early.
    static func captureBalls(timeLeftFraction: Double) -> Int {
        3 + Int((3 * min(1, max(0, timeLeftFraction))).rounded())
    }

    /// Applies typed characters and commits to the raid. `multiplier` = team
    /// advantage × level factor × badge bonus.
    static func apply(chars: Int, commits: Int, multiplier: Double, to raid: inout RaidState, now: Date) -> RaidHit {
        var hit = RaidHit()
        guard raid.status == .active else { return hit }
        if now >= raid.endsAt {
            raid.status = .lost
            return hit
        }

        var commitsLeft = max(0, commits)
        // Commits break the shield first.
        if raid.isShielded {
            let used = min(commitsLeft, raid.shieldCommitsLeft)
            raid.shieldCommitsLeft -= used
            commitsLeft -= used
            if used > 0 && !raid.isShielded { hit.shieldBroken = true }
            if raid.isShielded {
                hit.blocked = chars > 0 || commits > 0
                return hit
            }
        }

        var keyboard = Double(max(0, chars)) * damagePerCharacter
        if raid.enraged { keyboard *= enrageKeyboardFactor }
        let raw = (keyboard + Double(commitsLeft) * damagePerCommit) * max(0.1, multiplier)
        var damage = Int(raw.rounded())
        guard damage > 0 else { return hit }

        // Crossing 50% raises the shield: the hit stops at the threshold.
        let shieldHP = Int(Double(raid.maxHP) * shieldThreshold)
        if !raid.shieldTriggered, raid.hp - damage <= shieldHP {
            damage = max(0, raid.hp - shieldHP)
            raid.hp = shieldHP
            raid.shieldTriggered = true
            raid.shieldCommitsLeft = shieldCommits(stars: raid.stars)
            hit.shieldRaised = true
        } else {
            raid.hp = max(0, raid.hp - damage)
        }
        hit.damage = damage
        raid.totalDamage += damage

        if !raid.enraged, raid.hp > 0, raid.hpFraction <= enrageThreshold {
            raid.enraged = true
            hit.enragedNow = true
        }
        if raid.hp <= 0 {
            raid.status = .won
            raid.captureBalls = captureBalls(timeLeftFraction: raid.remaining(now: now) / max(1, raid.endsAt.timeIntervalSince(raid.startedAt)))
            hit.defeated = true
        }
        return hit
    }
}

/// Picks raid bosses: strong regulars for 1–3★, legendaries for 4–5★, each stepped
/// down its line to fit the stars' level (a 1★ Dragonite is a Dratini; a Lapras,
/// which has nothing below it, waits for a bigger raid). The pick is stable for a
/// given day and star count (so the preview doesn't reshuffle).
nonisolated enum RaidBossPicker {
    static let strongRegulars = [
        3, 6, 9, 65, 68, 94, 112, 130, 131, 143, 149, 248, 282, 306, 373, 376, 445, 448,
        461, 462, 466, 467, 473, 530, 553, 609, 612, 635, 697, 706, 715, 784, 887, 998,
    ]

    static func boss(stars: Int, day: Date, maxGeneration: Int = 9, calendar: Calendar = .current) -> Int {
        let dayIndex = Int(calendar.startOfDay(for: day).timeIntervalSinceReferenceDate / 86_400)
        var rng = SeededGenerator(seed: UInt64(max(0, dayIndex)) &* 31 &+ UInt64(stars))
        let pool = PokemonPool(maxGeneration: maxGeneration)
        let level = RaidLevels.bossLevel(stars: stars)
        func fitted(_ ids: [Int]) -> [Int] {
            var seen = Set<Int>()
            return ids.filter { $0 <= pool.lastSpeciesID }
                .compactMap { WildLevels.fitDown($0, level: level, lastSpeciesID: pool.lastSpeciesID)?.id }
                .filter { seen.insert($0).inserted }
        }
        if stars >= 4 {
            let legends = fitted(PokemonPool.legendaryIDs.sorted())
            if !legends.isEmpty { return legends[Int(rng.next() % UInt64(legends.count))] }
        }
        let regulars = fitted(strongRegulars)
        return regulars.isEmpty ? 4 : regulars[Int(rng.next() % UInt64(regulars.count))]
    }
}

// MARK: - Gyms

nonisolated enum BadgePerk: String, Sendable {
    case keyboard, commit, raid

    var label: String {
        switch self {
        case .keyboard: "keyboard XP"
        case .commit: "commit XP"
        case .raid: "raid damage"
        }
    }
    /// Bonus per badge, and the cap across all badges of that perk.
    var amount: Double { self == .raid ? 0.02 : 0.01 }
    var cap: Double { self == .raid ? 0.5 : 0.25 }
}

nonisolated enum GymRegion: String, CaseIterable, Sendable {
    case kanto, johto, hoenn, sinnoh, unova, kalos, galar, paldea

    var name: String { rawValue.capitalized }
    /// Later regions are tougher, so the badge journey keeps climbing.
    var levelOffset: Int {
        switch self {
        case .kanto: 0
        case .johto: 8
        case .hoenn: 14
        case .sinnoh: 20
        case .unova: 26
        case .kalos: 32
        case .galar: 38
        case .paldea: 44
        }
    }
}

nonisolated struct Gym: Identifiable, Sendable, Equatable {
    let region: GymRegion
    let leader: String
    let type: String
    let badge: String
    /// The leader's ace level in the original games (before the region offset).
    let aceLevel: Int
    let roster: [Int]
    /// How the opponent is introduced ("Gym Leader", "Elite Four", "Champion").
    var title: String = "Gym Leader"
    /// League members use a fixed level instead of ace level + region offset.
    var fixedLevel: Int? = nil
    /// Battle Tower opponent (plain arena, not the League's gold one).
    var isTower = false
    /// The battle background to use instead of the type's (Showdown art path).
    var scenery: String? = nil

    /// Unique id, e.g. "kanto-brock".
    var id: String {
        region.rawValue + "-" + leader.lowercased().replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: ".", with: "").replacingOccurrences(of: "&", with: "and")
    }
    var level: Int { min(100, fixedLevel ?? aceLevel + region.levelOffset) }
    /// Official badge artwork id (PokéAPI sprites/badges), nil for league members.
    var badgeArtID: Int? { GymCatalog.badgeArt[id] }
    var perk: BadgePerk {
        switch type {
        case "electric", "psychic", "fairy", "normal", "flying", "bug": .keyboard
        case "fire", "fighting", "steel", "rock", "ground", "dragon": .commit
        default: .raid
        }
    }
    var badgeName: String { "\(badge) Badge" }
    var firstWinCandy: Int { 5 + level / 10 }
    var rematchCandy: Int { 2 }
    var winXP: Int { level * 8 }
    var rematchXP: Int { level * 4 }
    var lossXP: Int { level * 2 }
}

nonisolated enum GymCatalog {
    private static func g(_ r: GymRegion, _ leader: String, _ type: String, _ badge: String,
                          _ ace: Int, _ roster: [Int]) -> Gym {
        Gym(region: r, leader: leader, type: type, badge: badge, aceLevel: ace, roster: roster)
    }

    /// Every official gym, region by region, in challenge order. (Alola has trials,
    /// not gyms, so it has no badges.)
    static let all: [Gym] = [
        // Kanto (FireRed/LeafGreen)
        g(.kanto, "Brock", "rock", "Boulder", 14, [74, 95]),
        g(.kanto, "Misty", "water", "Cascade", 21, [120, 121]),
        g(.kanto, "Lt. Surge", "electric", "Thunder", 24, [100, 25, 26]),
        g(.kanto, "Erika", "grass", "Rainbow", 29, [71, 114, 45]),
        g(.kanto, "Koga", "poison", "Soul", 43, [109, 89, 110]),
        g(.kanto, "Sabrina", "psychic", "Marsh", 43, [64, 122, 65]),
        g(.kanto, "Blaine", "fire", "Volcano", 47, [77, 78, 59]),
        g(.kanto, "Giovanni", "ground", "Earth", 50, [34, 31, 112]),
        // Johto (HeartGold/SoulSilver)
        g(.johto, "Falkner", "flying", "Zephyr", 9, [16, 17]),
        g(.johto, "Bugsy", "bug", "Hive", 16, [11, 14, 123]),
        g(.johto, "Whitney", "normal", "Plain", 20, [35, 241]),
        g(.johto, "Morty", "ghost", "Fog", 25, [92, 93, 94]),
        g(.johto, "Chuck", "fighting", "Storm", 31, [57, 62]),
        g(.johto, "Jasmine", "steel", "Mineral", 35, [81, 208]),
        g(.johto, "Pryce", "ice", "Glacier", 34, [86, 87, 221]),
        g(.johto, "Clair", "dragon", "Rising", 40, [148, 230]),
        // Hoenn (Emerald)
        g(.hoenn, "Roxanne", "rock", "Stone", 15, [74, 299]),
        g(.hoenn, "Brawly", "fighting", "Knuckle", 19, [66, 307, 296]),
        g(.hoenn, "Wattson", "electric", "Dynamo", 24, [81, 82, 310]),
        g(.hoenn, "Flannery", "fire", "Heat", 29, [218, 322, 324]),
        g(.hoenn, "Norman", "normal", "Balance", 31, [288, 264, 289]),
        g(.hoenn, "Winona", "flying", "Feather", 33, [279, 227, 334]),
        g(.hoenn, "Tate & Liza", "psychic", "Mind", 42, [178, 337, 338]),
        g(.hoenn, "Juan", "water", "Rain", 46, [340, 364, 230]),
        // Sinnoh (Platinum)
        g(.sinnoh, "Roark", "rock", "Coal", 14, [74, 95, 408]),
        g(.sinnoh, "Gardenia", "grass", "Forest", 22, [420, 387, 407]),
        g(.sinnoh, "Fantina", "ghost", "Relic", 26, [355, 93, 429]),
        g(.sinnoh, "Maylene", "fighting", "Cobble", 32, [307, 67, 448]),
        g(.sinnoh, "Crasher Wake", "water", "Fen", 37, [195, 130, 419]),
        g(.sinnoh, "Byron", "steel", "Mine", 41, [436, 208, 411]),
        g(.sinnoh, "Candice", "ice", "Icicle", 44, [215, 460, 478]),
        g(.sinnoh, "Volkner", "electric", "Beacon", 50, [135, 405, 466]),
        // Unova (Black/White)
        g(.unova, "Cilan", "grass", "Trio", 14, [506, 511]),
        g(.unova, "Lenora", "normal", "Basic", 20, [507, 505]),
        g(.unova, "Burgh", "bug", "Insect", 23, [544, 557, 542]),
        g(.unova, "Elesa", "electric", "Bolt", 27, [587, 523]),
        g(.unova, "Clay", "ground", "Quake", 31, [552, 536, 530]),
        g(.unova, "Skyla", "flying", "Jet", 35, [528, 521, 581]),
        g(.unova, "Brycen", "ice", "Freeze", 39, [583, 615, 614]),
        g(.unova, "Drayden", "dragon", "Legend", 43, [611, 621, 612]),
        // Kalos (X/Y)
        g(.kalos, "Viola", "bug", "Bug", 12, [283, 666]),
        g(.kalos, "Grant", "rock", "Cliff", 25, [698, 696]),
        g(.kalos, "Korrina", "fighting", "Rumble", 32, [619, 67, 701]),
        g(.kalos, "Ramos", "grass", "Plant", 34, [189, 70, 673]),
        g(.kalos, "Clemont", "electric", "Voltage", 37, [587, 82, 695]),
        g(.kalos, "Valerie", "fairy", "Fairy", 42, [122, 303, 700]),
        g(.kalos, "Olympia", "psychic", "Psychic", 48, [561, 199, 678]),
        g(.kalos, "Wulfric", "ice", "Iceberg", 59, [460, 615, 713]),
        // Galar (Sword)
        g(.galar, "Milo", "grass", "Grass", 20, [829, 830]),
        g(.galar, "Nessa", "water", "Water", 24, [118, 846, 834]),
        g(.galar, "Kabu", "fire", "Fire", 27, [38, 59, 851]),
        g(.galar, "Bea", "fighting", "Fighting", 36, [237, 675, 68]),
        g(.galar, "Opal", "fairy", "Fairy", 38, [303, 468, 869]),
        g(.galar, "Gordie", "rock", "Rock", 42, [689, 874, 839]),
        g(.galar, "Piers", "dark", "Dark", 48, [560, 687, 862]),
        g(.galar, "Raihan", "dragon", "Dragon", 50, [330, 844, 884]),
        // Paldea (Scarlet/Violet), in recommended order
        g(.paldea, "Katy", "bug", "Cortondo", 15, [919, 917, 216]),
        g(.paldea, "Brassius", "grass", "Artazon", 17, [548, 928, 185]),
        g(.paldea, "Iono", "electric", "Levincia", 24, [940, 404, 939]),
        g(.paldea, "Kofu", "water", "Cascarrafa", 30, [976, 961, 740]),
        g(.paldea, "Larry", "normal", "Medali", 36, [775, 982, 398]),
        g(.paldea, "Ryme", "ghost", "Montenevera", 42, [354, 778, 972]),
        g(.paldea, "Tulip", "psychic", "Alfornada", 45, [981, 282, 956]),
        g(.paldea, "Grusha", "ice", "Glaseado", 48, [873, 614, 975]),
    ]

    static func gym(id: String) -> Gym? { all.first { $0.id == id } }

    /// Gym id → official badge artwork (PokéAPI sprites/badges/{n}.png).
    static let badgeArt: [String: Int] = {
        let artByRegion: [GymRegion: [Int]] = [
            .kanto: Array(1...8), .johto: Array(9...16), .hoenn: Array(17...24),
            // Sinnoh order in the art is Coal, Forest, Cobble, Fen, Relic, Mine, Icicle, Beacon.
            .sinnoh: [25, 26, 29, 27, 28, 30, 31, 32],
            .unova: [33, 34, 36, 37, 38, 39, 40, 41],
            .kalos: Array(43...50),
            .galar: [51, 52, 53, 54, 56, 57, 59, 60],
            .paldea: Array(70...77),
        ]
        var map: [String: Int] = [:]
        for region in GymRegion.allCases {
            for (gym, art) in zip(gyms(in: region), artByRegion[region] ?? []) { map[gym.id] = art }
        }
        return map
    }()
    static func gyms(in region: GymRegion) -> [Gym] { all.filter { $0.region == region } }

    /// Account-wide multiplier bonus from earned badges for a perk category (capped).
    static func badgeBonus(_ perk: BadgePerk, badges: Set<String>) -> Double {
        min(perk.cap, Double(all.filter { badges.contains($0.id) && $0.perk == perk }.count) * perk.amount)
    }

    /// Converts badges saved by the old 18-gym catalog (keyed by type) into the first
    /// not-yet-earned official gym of that type, keeping every other badge as-is.
    static func migrateLegacyBadges(_ badges: Set<String>) -> Set<String> {
        let legacy = badges.filter { TypeChart.allTypes.contains($0) }
        guard !legacy.isEmpty else { return badges }
        var result = badges.subtracting(legacy)
        for type in TypeChart.allTypes where legacy.contains(type) {
            if let gym = all.first(where: { $0.type == type && !result.contains($0.id) }) {
                result.insert(gym.id)
            }
        }
        return result
    }

    /// Picks the best 3 fighters: level weighted by type matchup vs the gym type.
    /// How many of your Pokémon fight a gym.
    static let lineupSize = 3

    static func lineup<T>(from candidates: [T], vsType: String, types: (T) -> [String], level: (T) -> Int, size: Int = lineupSize) -> [T] {
        let scored = candidates.enumerated().map { offset, mon -> (T, Double, Int) in
            let attack = TypeChart.bestMove(attackerTypes: types(mon), defender: [vsType]).multiplier
            let defense = TypeChart.effectiveness(attack: vsType, defender: types(mon))
            let score = Double(level(mon)) * (0.6 + 0.4 * attack) / (0.75 + 0.25 * defense)
            return (mon, score, offset)
        }
        return scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }.prefix(size).map(\.0)
    }
}

// MARK: - Battle energy

nonisolated enum BattleEnergy {
    static let cap = 5
    static let charactersPerEnergy = 2_000
    static let starting = 3

    /// Energy earned since the marks; returns (newEnergy, newCharMark, newCommitMark).
    /// Work done while full is not banked.
    static func refill(energy: Int, charMark: Int, commitMark: Int,
                       lifetimeChars: Int, lifetimeCommits: Int) -> (energy: Int, charMark: Int, commitMark: Int) {
        let charUnits = max(0, lifetimeChars - charMark) / charactersPerEnergy
        let commitUnits = max(0, lifetimeCommits - commitMark)
        let newEnergy = min(cap, energy + charUnits + commitUnits)
        return (newEnergy, charMark + charUnits * charactersPerEnergy, lifetimeCommits)
    }
}
