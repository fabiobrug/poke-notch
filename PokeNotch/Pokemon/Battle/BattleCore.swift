//
//  BattleCore.swift
//  PokeNotch
//
//  Pure battle rules: the 18-type chart, stat scaling and a deterministic, stepwise
//  3v3 battle engine. The UI only animates the events the engine emits, so every
//  outcome is reproducible from a seed and unit tested.
//

import Foundation

// MARK: - Type chart

nonisolated enum TypeChart {
    static let allTypes = [
        "normal", "fire", "water", "electric", "grass", "ice", "fighting", "poison", "ground",
        "flying", "psychic", "bug", "rock", "ghost", "dragon", "dark", "steel", "fairy",
    ]

    /// attack type → (defending type → multiplier). Missing entries are 1×.
    private static let chart: [String: [String: Double]] = [
        "normal": ["rock": 0.5, "ghost": 0, "steel": 0.5],
        "fire": ["fire": 0.5, "water": 0.5, "grass": 2, "ice": 2, "bug": 2, "rock": 0.5, "dragon": 0.5, "steel": 2],
        "water": ["fire": 2, "water": 0.5, "grass": 0.5, "ground": 2, "rock": 2, "dragon": 0.5],
        "electric": ["water": 2, "electric": 0.5, "grass": 0.5, "ground": 0, "flying": 2, "dragon": 0.5],
        "grass": ["fire": 0.5, "water": 2, "grass": 0.5, "poison": 0.5, "ground": 2, "flying": 0.5,
                  "bug": 0.5, "rock": 2, "dragon": 0.5, "steel": 0.5],
        "ice": ["fire": 0.5, "water": 0.5, "grass": 2, "ice": 0.5, "ground": 2, "flying": 2, "dragon": 2, "steel": 0.5],
        "fighting": ["normal": 2, "ice": 2, "poison": 0.5, "flying": 0.5, "psychic": 0.5, "bug": 0.5,
                     "rock": 2, "ghost": 0, "dark": 2, "steel": 2, "fairy": 0.5],
        "poison": ["grass": 2, "poison": 0.5, "ground": 0.5, "rock": 0.5, "ghost": 0.5, "steel": 0, "fairy": 2],
        "ground": ["fire": 2, "electric": 2, "grass": 0.5, "poison": 2, "flying": 0, "bug": 0.5, "rock": 2, "steel": 2],
        "flying": ["electric": 0.5, "grass": 2, "fighting": 2, "bug": 2, "rock": 0.5, "steel": 0.5],
        "psychic": ["fighting": 2, "poison": 2, "psychic": 0.5, "dark": 0, "steel": 0.5],
        "bug": ["fire": 0.5, "grass": 2, "fighting": 0.5, "poison": 0.5, "flying": 0.5, "psychic": 2,
                "ghost": 0.5, "dark": 2, "steel": 0.5, "fairy": 0.5],
        "rock": ["fire": 2, "ice": 2, "fighting": 0.5, "ground": 0.5, "flying": 2, "bug": 2, "steel": 0.5],
        "ghost": ["normal": 0, "psychic": 2, "ghost": 2, "dark": 0.5],
        "dragon": ["dragon": 2, "steel": 0.5, "fairy": 0],
        "dark": ["fighting": 0.5, "psychic": 2, "ghost": 2, "dark": 0.5, "fairy": 0.5],
        "steel": ["fire": 0.5, "water": 0.5, "electric": 0.5, "ice": 2, "rock": 2, "steel": 0.5, "fairy": 2],
        "fairy": ["fire": 0.5, "fighting": 2, "poison": 0.5, "dragon": 2, "dark": 2, "steel": 0.5],
    ]

    /// Multiplier of an attack of `attack` type against a defender with `defender` types.
    static func effectiveness(attack: String, defender: [String]) -> Double {
        let row = chart[attack.lowercased()] ?? [:]
        return defender.reduce(1.0) { $0 * (row[$1.lowercased()] ?? 1.0) }
    }

    /// The attacker's best own type against the defender (every Pokémon attacks with
    /// its own types — always STAB). Falls back to "normal" for typeless data.
    static func bestMove(attackerTypes: [String], defender: [String]) -> (type: String, multiplier: Double) {
        let types = attackerTypes.isEmpty ? ["normal"] : attackerTypes
        return types
            .map { ($0, effectiveness(attack: $0, defender: defender)) }
            .max { $0.1 < $1.1 } ?? ("normal", 1)
    }
}

// MARK: - Stats

nonisolated struct BaseStats: Codable, Sendable, Equatable {
    var hp: Int
    var attack: Int
    var defense: Int
    var spAttack: Int
    var spDefense: Int
    var speed: Int

    /// Used when PokéAPI can't be reached — a middle-of-the-road Pokémon.
    static let fallback = BaseStats(hp: 70, attack: 75, defense: 70, spAttack: 75, spDefense: 70, speed: 70)
}

nonisolated struct BattleStats: Sendable, Equatable {
    var maxHP: Int
    var attack: Int
    var defense: Int
    var spAttack: Int
    var spDefense: Int
    var speed: Int

    /// Mainline-style scaling (no IVs/EVs/natures): each prestige star adds +3%;
    /// `training` is an extra multiplier for elite trainers (League: their Pokémon
    /// are fully trained, like EVs/IVs in the games).
    static func compute(base: BaseStats, level: Int, prestige: Int = 0, training: Double = 0) -> BattleStats {
        let l = max(1, level)
        let boost = (1 + 0.03 * Double(max(0, prestige))) * (1 + max(0, training))
        func stat(_ b: Int) -> Int { Int((Double(2 * b * l / 100 + 5) * boost).rounded()) }
        let hp = Int((Double(2 * base.hp * l / 100 + l + 10) * boost).rounded())
        return BattleStats(maxHP: hp, attack: stat(base.attack), defense: stat(base.defense),
                           spAttack: stat(base.spAttack), spDefense: stat(base.spDefense), speed: stat(base.speed))
    }
}

// MARK: - Engine

nonisolated enum BattleSide: String, Sendable, Equatable {
    case player, opponent
    var other: BattleSide { self == .player ? .opponent : .player }
}

/// What a combatant becomes when it Mega Evolves mid-battle.
nonisolated struct MegaTransform: Sendable, Equatable {
    let name: String
    let types: [String]
    let stats: BattleStats
    let spritePath: String?
}

nonisolated struct Combatant: Sendable, Equatable, Identifiable {
    let id: String
    private(set) var name: String
    private(set) var types: [String]
    let level: Int
    private(set) var stats: BattleStats
    private(set) var spritePath: String?
    /// Up to four real moves (see MoveCatalog). Falls back to type-matched moves.
    let moves: [BattleMove]
    var hp: Int
    /// Its Mega form, if it holds the stone (one Mega Evolution per side per battle).
    let mega: MegaTransform?
    private(set) var hasMegaEvolved = false

    init(id: String, name: String, types: [String], level: Int, stats: BattleStats, spritePath: String?,
         moves: [BattleMove]? = nil, mega: MegaTransform? = nil) {
        self.id = id
        self.name = name
        self.types = types
        self.level = level
        self.stats = stats
        self.spritePath = spritePath
        let known = moves ?? []
        self.moves = known.isEmpty ? MoveCatalog.fallback(types: types, level: level) : known
        self.hp = stats.maxHP
        self.mega = mega
    }

    /// Becomes its Mega form, keeping its HP fraction.
    mutating func megaEvolve() {
        guard let mega, !hasMegaEvolved else { return }
        let fraction = hpFraction
        name = mega.name
        types = mega.types
        stats = mega.stats
        spritePath = mega.spritePath ?? spritePath
        hp = max(1, Int((Double(mega.stats.maxHP) * fraction).rounded()))
        hasMegaEvolved = true
    }

    var isFainted: Bool { hp <= 0 }
    var hpFraction: Double { Double(max(0, hp)) / Double(max(1, stats.maxHP)) }
}

nonisolated enum BattleEvent: Sendable, Equatable {
    case attack(side: BattleSide, attacker: Int, target: Int, move: BattleMove, damage: Int,
                effectiveness: Double, critical: Bool, special: Bool)
    case faint(side: BattleSide, index: Int)
    /// The trainer called its Pokémon back (a voluntary switch; `.switchIn` follows).
    case recall(side: BattleSide, index: Int)
    case switchIn(side: BattleSide, index: Int)
    case megaEvolve(side: BattleSide, index: Int, from: String, into: String)
    case victory(BattleSide)
}

nonisolated struct BattleEngine: Sendable {
    static let specialMultiplier = 2.0
    /// Chance to pick the second-best move instead of the best (keeps fights varied).
    static let secondChoiceChance = 0.3
    /// Safety valve: after this many actions the side with more HP left wins.
    static let maxActions = 90

    private(set) var player: [Combatant]
    private(set) var opponent: [Combatant]
    private(set) var playerIndex = 0
    private(set) var opponentIndex = 0
    private(set) var winner: BattleSide?
    private var queue: [BattleSide] = []
    private var actions = 0
    private var rng: SeededGenerator
    /// How often the opponent picks its second-best move (0 = always optimal).
    private let opponentVariety: Double
    /// Each side may Mega Evolve once per battle.
    private(set) var megaUsed: Set<BattleSide> = []
    /// The player's Pokémon fainted and they still have two or more left: they pick
    /// who comes out next (free, like the games) via `sendReplacement`. `step()`
    /// falls back to the next one in party order.
    private(set) var awaitingPlayerReplacement = false

    init(player: [Combatant], opponent: [Combatant], seed: UInt64, opponentVariety: Double = BattleEngine.secondChoiceChance) {
        self.player = player
        self.opponent = opponent
        self.opponentVariety = opponentVariety
        self.rng = SeededGenerator(seed: seed)
        if player.isEmpty { winner = .opponent } else if opponent.isEmpty { winner = .player }
    }

    func team(_ side: BattleSide) -> [Combatant] { side == .player ? player : opponent }
    func activeIndex(_ side: BattleSide) -> Int { side == .player ? playerIndex : opponentIndex }
    var isOver: Bool { winner != nil }

    /// Can the player send in party member `index` right now (a switch, or the pick
    /// after a faint)?
    func canSwitch(to index: Int) -> Bool {
        guard winner == nil, player.indices.contains(index), !player[index].isFainted else { return false }
        return awaitingPlayerReplacement || index != playerIndex
    }

    /// Sends out the player's pick after a faint. Free — it doesn't use a turn.
    mutating func sendReplacement(_ index: Int) -> [BattleEvent] {
        guard awaitingPlayerReplacement, canSwitch(to: index) else { return [] }
        awaitingPlayerReplacement = false
        playerIndex = index
        return [.switchIn(side: .player, index: index)]
    }

    /// Plays exactly one action (one attack plus its consequences). `playerSpecial`
    /// powers up the player's attack if it's the player's turn; the returned events
    /// say whether it was used.
    ///
    /// `playerSwitch` asks to switch to that party member. Like the games, a switch
    /// is the player's action for the round and goes before any attack: it happens
    /// on this step if the player hasn't acted yet this round (the opponent then
    /// attacks the newcomer), otherwise at the start of the next round.
    mutating func step(playerSpecial: Bool = false, playerSwitch: Int? = nil) -> [BattleEvent] {
        guard winner == nil else { return [] }
        if awaitingPlayerReplacement {
            let pick = playerSwitch.flatMap { canSwitch(to: $0) ? $0 : nil }
                ?? player.firstIndex { !$0.isFainted } ?? playerIndex
            return sendReplacement(pick)
        }
        if queue.isEmpty {
            let p = player[playerIndex].stats.speed
            let o = opponent[opponentIndex].stats.speed
            queue = p >= o ? [.player, .opponent] : [.opponent, .player]
        }
        if let target = playerSwitch, canSwitch(to: target), queue.contains(.player) {
            queue.removeAll { $0 == .player }
            let from = playerIndex
            playerIndex = target
            actions += 1
            return [.recall(side: .player, index: from), .switchIn(side: .player, index: target)] + endIfTooLong()
        }
        let side = queue.removeFirst()
        var events: [BattleEvent] = []
        // Mega Evolution: the first stone-holder to take its turn transforms (once per side).
        if !megaUsed.contains(side), team(side)[activeIndex(side)].mega != nil,
           !team(side)[activeIndex(side)].hasMegaEvolved {
            let index = activeIndex(side)
            let before = team(side)[index].name
            mutate(side) { $0[index].megaEvolve() }
            megaUsed.insert(side)
            events.append(.megaEvolve(side: side, index: index, from: before, into: team(side)[index].name))
        }
        let attacker = team(side)[activeIndex(side)]
        let targetSide = side.other
        let targetIndex = activeIndex(targetSide)
        let target = team(targetSide)[targetIndex]

        let move = chooseMove(attacker: attacker, target: target,
                              variety: side == .player ? Self.secondChoiceChance : opponentVariety)
        let effectiveness = TypeChart.effectiveness(attack: move.type, defender: target.types)
        let special = side == .player && playerSpecial
        let critical = Double(rng.next() % 10_000) / 10_000 < 1.0 / 16.0
        let roll = 0.85 + 0.15 * Double(rng.next() % 10_000) / 10_000
        let damage = Self.damage(attacker: attacker, defender: target, move: move,
                                 critical: critical, special: special, roll: roll)

        events.append(.attack(side: side, attacker: activeIndex(side), target: targetIndex,
                              move: move, damage: damage, effectiveness: effectiveness,
                              critical: critical, special: special))
        mutate(targetSide) { $0[targetIndex].hp = max(0, $0[targetIndex].hp - damage) }
        actions += 1

        if team(targetSide)[targetIndex].isFainted {
            events.append(.faint(side: targetSide, index: targetIndex))
            queue.removeAll { $0 == targetSide } // a fainted Pokémon doesn't act this round
            let usable = team(targetSide).indices.filter { !team(targetSide)[$0].isFainted }
            if usable.isEmpty {
                winner = side
                events.append(.victory(side))
                return events
            } else if targetSide == .player, usable.count > 1 {
                awaitingPlayerReplacement = true // the player chooses who's next
            } else {
                if targetSide == .player { playerIndex = usable[0] } else { opponentIndex = usable[0] }
                events.append(.switchIn(side: targetSide, index: usable[0]))
            }
        }

        return events + endIfTooLong()
    }

    /// Safety valve: past `maxActions`, the side with more HP left wins.
    private mutating func endIfTooLong() -> [BattleEvent] {
        guard actions >= Self.maxActions, winner == nil else { return [] }
        let winnerSide: BattleSide = remainingHP(.player) >= remainingHP(.opponent) ? .player : .opponent
        winner = winnerSide
        awaitingPlayerReplacement = false
        return [.victory(winnerSide)]
    }

    /// Plays the battle to the end (used by "Skip" and tests).
    mutating func runToEnd() -> [BattleEvent] {
        var all: [BattleEvent] = []
        while winner == nil { all += step() }
        return all
    }

    /// Best move for the matchup, sometimes the runner-up (seeded) for variety.
    private mutating func chooseMove(attacker: Combatant, target: Combatant, variety: Double) -> BattleMove {
        let ranked = MoveCatalog.ranked(attacker.moves, attackerTypes: attacker.types,
                                        attack: attacker.stats.attack, spAttack: attacker.stats.spAttack,
                                        defenderTypes: target.types,
                                        defense: target.stats.defense, spDefense: target.stats.spDefense)
        guard let best = ranked.first else { return BattleMove(id: "struggle", type: "normal", power: 50, physical: true) }
        if ranked.count > 1, Double(rng.next() % 10_000) / 10_000 < variety,
           TypeChart.effectiveness(attack: ranked[1].type, defender: target.types) > 0 {
            return ranked[1]
        }
        return best
    }

    private func remainingHP(_ side: BattleSide) -> Double {
        let members = team(side)
        return members.reduce(0) { $0 + $1.hpFraction } / Double(max(1, members.count))
    }

    private mutating func mutate(_ side: BattleSide, _ body: (inout [Combatant]) -> Void) {
        if side == .player { body(&player) } else { body(&opponent) }
    }

    /// Mainline-style damage for a real move (physical vs special, STAB, type chart).
    static func damage(attacker: Combatant, defender: Combatant, move: BattleMove,
                       critical: Bool, special: Bool, roll: Double) -> Int {
        let multiplier = TypeChart.effectiveness(attack: move.type, defender: defender.types)
        guard multiplier > 0 else { return 0 }
        let atk = Double(move.physical ? attacker.stats.attack : attacker.stats.spAttack)
        let def = Double(max(1, move.physical ? defender.stats.defense : defender.stats.spDefense))
        let base = ((2 * Double(attacker.level) / 5 + 2) * Double(move.power) * atk / def) / 50 + 2
        let stab = attacker.types.map { $0.lowercased() }.contains(move.type) ? 1.5 : 1
        let total = base * stab * multiplier * (critical ? 1.5 : 1) * (special ? specialMultiplier : 1) * roll
        return max(1, Int(total.rounded()))
    }
}
