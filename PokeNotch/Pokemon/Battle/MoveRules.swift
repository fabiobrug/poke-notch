//
//  MoveRules.swift
//  PokeNotch
//
//  How each move in MoveCatalog behaves in battle, like the mainline games:
//  accuracy, priority, critical-hit ratio, multi-hit, recoil, draining, recharge,
//  two-turn moves, lock-in moves, binding/trapping and secondary effects (status,
//  flinch, confusion, stat changes). Mechanics follow the DS games (Gen 4/5);
//  move numbers follow the newest games. Pure data; the engine applies it.
//

import Foundation

// MARK: - Conditions and stats

/// A major status condition (only one at a time; it stays when the Pokémon switches out).
nonisolated enum MajorStatus: String, Sendable, Equatable {
    case burn, paralysis, poison, badPoison, freeze

    /// The tag on the HP box, as in the games.
    var tag: String {
        switch self {
        case .burn: "BRN"
        case .paralysis: "PAR"
        case .poison, .badPoison: "PSN"
        case .freeze: "FRZ"
        }
    }

    /// The type whose color the tag borrows.
    var colorType: String {
        switch self {
        case .burn: "fire"
        case .paralysis: "electric"
        case .poison, .badPoison: "poison"
        case .freeze: "ice"
        }
    }
}

/// A stat that battle stages (−6…+6) apply to.
nonisolated enum BattleStat: String, Sendable, Equatable, Hashable, CaseIterable {
    case attack, defense, spAttack, spDefense, speed, accuracy, evasion

    /// The games' wording ("The foe's Onix's Defense fell!").
    var displayName: String {
        switch self {
        case .attack: "Attack"
        case .defense: "Defense"
        case .spAttack: "Sp. Atk"
        case .spDefense: "Sp. Def"
        case .speed: "Speed"
        case .accuracy: "accuracy"
        case .evasion: "evasiveness"
        }
    }
}

nonisolated struct StatChange: Sendable, Equatable {
    let stat: BattleStat
    let stages: Int
}

/// A secondary effect a damaging move may have.
nonisolated enum SecondaryEffect: Sendable, Equatable {
    case status(MajorStatus)
    case flinch
    case confuse
    /// Lowers the target's stat.
    case lower(BattleStat, Int)
    /// Raises the user's stats (Ancient Power, Metal Claw…).
    case raiseSelf([StatChange])
}

nonisolated struct MoveEffectChance: Sendable, Equatable {
    /// Percent chance (100 = always).
    let chance: Int
    let effect: SecondaryEffect
}

/// Mechanics beyond "hit and maybe add an effect".
nonisolated enum MoveSpecial: Sendable, Equatable {
    case none
    /// Hyper Beam & co.: the user must recharge next turn.
    case recharge
    /// Two-turn moves. `semiInvulnerable` = out of reach while charging (Fly, Dig).
    case charge(semiInvulnerable: Bool, boost: StatChange?)
    /// Outrage, Petal Dance: 2–3 turns, then the user becomes confused.
    case rampage
    /// Up to five turns, doubling each hit.
    case rollout
    /// Doubles on each consecutive use (max 160).
    case furyCutter
    /// Fire Spin, Sand Tomb: 1/16 damage per turn for 4–5 turns, can't switch.
    case binding
    /// Spirit Shackle, Anchor Shot: the target can't switch out.
    case trap
    /// Both Pokémon can't switch out.
    case jawLock
    /// U-turn, Volt Switch: the user switches out after the hit.
    case uTurn
    /// Dragon Tail: the target is dragged out and replaced by a random party member.
    case dragTarget
    /// Jump Kick, High Jump Kick: the user loses half its max HP if it misses.
    case crashOnMiss
    /// Steel Beam: the user loses half its max HP.
    case halfHPCost
    /// Clear Smog: resets the target's stat changes.
    case clearTargetStats
    /// First Impression: only works on the user's first turn out.
    case firstTurnOnly
    /// Sucker Punch: fails if the target already moved this turn or isn't attacking.
    case suckerPunch
}

/// Moves whose power depends on the situation.
nonisolated enum PowerRule: Sendable, Equatable {
    case normal
    case brine           // ×2 if the target is at half HP or less
    case hex             // ×2 if the target has a status condition
    case venoshock       // ×2 if the target is poisoned
    case facade          // ×2 if the user is burned, poisoned or paralyzed
    case acrobatics      // ×2 without a held item (battles here have no items)
    case payback         // ×2 if the target already moved this turn
    case revenge         // ×2 if the target hit the user this turn (Revenge, Avalanche)
    case assurance       // ×2 if the target already took damage this turn
    case lashOut         // ×2 if the user's stats were lowered this turn
    case stompingTantrum // ×2 if the user's last move failed
    case hpScaled        // power × HP left (Dragon Energy)
}

nonisolated struct MoveData: Sendable, Equatable {
    /// nil = never misses (Swift, Aerial Ace…).
    var accuracy: Int? = 100
    var priority = 0
    /// 0 = 1/16, 1 = 1/8 (high critical-hit ratio), 2 = 1/4…
    var critStage = 0
    var alwaysCrit = false
    var hits: ClosedRange<Int> = 1...1
    var recoil = 0.0
    var drain = 0.0
    var effects: [MoveEffectChance] = []
    /// Always applied to the user after the hit (Close Combat, Overheat…).
    var selfChanges: [StatChange] = []
    var special: MoveSpecial = .none
    var powerRule: PowerRule = .normal
    /// Psyshock/Psystrike: special move that hits the target's Defense.
    var usesTargetDefense = false
    /// Foul Play: uses the target's Attack.
    var usesTargetAttack = false
    /// Darkest Lariat: ignores the target's stat changes.
    var ignoresTargetStages = false
    /// Flame Wheel, Flare Blitz…: thaws the user out.
    var thawsUser = false
    /// Freeze-Dry: super effective on Water types.
    var superEffectiveOnWater = false
    /// Moves that can hit a target that's flying/underground, with their multiplier.
    var hitsSemiInvulnerable: [String: Double] = [:]

    /// Can it drive a battle on its own with no drawback (for fallback movesets)?
    var isPlain: Bool {
        special == .none && selfChanges.isEmpty && powerRule == .normal && recoil == 0 && (accuracy ?? 100) >= 85
    }

    // Builders (order-free, keep the table readable).
    func acc(_ value: Int?) -> MoveData { var m = self; m.accuracy = value; return m }
    func prio(_ value: Int) -> MoveData { var m = self; m.priority = value; return m }
    func highCrit() -> MoveData { var m = self; m.critStage = 1; return m }
    func alwaysCrits() -> MoveData { var m = self; m.alwaysCrit = true; return m }
    func hits(_ range: ClosedRange<Int>) -> MoveData { var m = self; m.hits = range; return m }
    func recoil(_ fraction: Double) -> MoveData { var m = self; m.recoil = fraction; return m }
    func drain(_ fraction: Double) -> MoveData { var m = self; m.drain = fraction; return m }
    func fx(_ chance: Int, _ effect: SecondaryEffect) -> MoveData {
        var m = self; m.effects.append(MoveEffectChance(chance: chance, effect: effect)); return m
    }
    func burn(_ chance: Int) -> MoveData { fx(chance, .status(.burn)) }
    func par(_ chance: Int) -> MoveData { fx(chance, .status(.paralysis)) }
    func psn(_ chance: Int) -> MoveData { fx(chance, .status(.poison)) }
    func frz(_ chance: Int) -> MoveData { fx(chance, .status(.freeze)) }
    func flinch(_ chance: Int) -> MoveData { fx(chance, .flinch) }
    func confuse(_ chance: Int) -> MoveData { fx(chance, .confuse) }
    func lower(_ stat: BattleStat, _ stages: Int = 1, _ chance: Int = 100) -> MoveData { fx(chance, .lower(stat, stages)) }
    func raise(_ stat: BattleStat, _ stages: Int = 1, _ chance: Int = 100) -> MoveData {
        fx(chance, .raiseSelf([StatChange(stat: stat, stages: stages)]))
    }
    func raiseAll(_ chance: Int) -> MoveData {
        fx(chance, .raiseSelf([.attack, .defense, .spAttack, .spDefense, .speed].map { StatChange(stat: $0, stages: 1) }))
    }
    func selfDrop(_ changes: (BattleStat, Int)...) -> MoveData {
        var m = self; m.selfChanges += changes.map { StatChange(stat: $0.0, stages: -$0.1) }; return m
    }
    func selfRaise(_ stat: BattleStat, _ stages: Int = 1) -> MoveData {
        var m = self; m.selfChanges.append(StatChange(stat: stat, stages: stages)); return m
    }
    func special(_ value: MoveSpecial) -> MoveData { var m = self; m.special = value; return m }
    func power(_ rule: PowerRule) -> MoveData { var m = self; m.powerRule = rule; return m }
    func targetDefense() -> MoveData { var m = self; m.usesTargetDefense = true; return m }
    func targetAttack() -> MoveData { var m = self; m.usesTargetAttack = true; return m }
    func ignoreStages() -> MoveData { var m = self; m.ignoresTargetStages = true; return m }
    func thaws() -> MoveData { var m = self; m.thawsUser = true; return m }
    func freezeDry() -> MoveData { var m = self; m.superEffectiveOnWater = true; return m }
    func reaches(_ hiding: [String: Double]) -> MoveData { var m = self; m.hitsSemiInvulnerable = hiding; return m }
}

// MARK: - Table

nonisolated enum MoveRules {
    private static let m = MoveData()
    private static let multi = 2...5
    private static let airborne: [String: Double] = ["fly": 1, "bounce": 1]

    static func data(for id: String) -> MoveData { table[id] ?? m }

    /// Only moves that differ from "100% accurate, no effect" are listed.
    private static let table: [String: MoveData] = [
        // Moves only certain Pokémon learn
        "freeze-shock": m.acc(90).par(30).special(.charge(semiInvulnerable: false, boost: nil)),
        "ice-burn": m.acc(90).burn(30).special(.charge(semiInvulnerable: false, boost: nil)),
        "fusion-flare": m.thaws(),
        "glaciate": m.acc(95).lower(.speed),
        "prismatic-laser": m.special(.recharge),
        "psycho-boost": m.acc(90).selfDrop((.spAttack, 2)),
        "hyperspace-hole": m.acc(nil),
        "hyperspace-fury": m.acc(nil).selfDrop((.defense, 1)),
        "seed-flare": m.acc(85).lower(.spDefense, 2, 40),
        "ivy-cudgel": m.highCrit(),
        "sacred-sword": m.ignoreStages(),
        "thousand-arrows": m.reaches(airborne),
        "thousand-waves": m.special(.trap),
        "bleakwind-storm": m.acc(80).lower(.speed, 1, 30),
        "wildbolt-storm": m.acc(80).par(20),
        "sandsear-storm": m.acc(80).burn(20),
        "springtide-storm": m.acc(80).lower(.attack, 1, 30),

        // Normal
        "quick-attack": m.prio(1),
        "rapid-spin": m.selfRaise(.speed),
        "cut": m.acc(95),
        "swift": m.acc(nil),
        "stomp": m.flinch(30),
        "headbutt": m.flinch(30),
        "facade": m.power(.facade),
        "crush-claw": m.acc(95).lower(.defense, 1, 50),
        "slam": m.acc(75),
        "hyper-fang": m.acc(90).flinch(10),
        "mega-punch": m.acc(85),
        "extreme-speed": m.prio(2),
        "body-slam": m.par(30),
        "take-down": m.acc(85).recoil(1.0 / 4),
        "double-edge": m.recoil(1.0 / 3),
        "mega-kick": m.acc(75),
        "hyper-beam": m.acc(90).special(.recharge),
        "giga-impact": m.acc(90).special(.recharge),

        // Fire
        "ember": m.burn(10),
        "fire-spin": m.acc(85).special(.binding),
        "flame-charge": m.selfRaise(.speed),
        "flame-wheel": m.burn(10).thaws(),
        "fire-fang": m.acc(95).burn(10).flinch(10),
        "fire-punch": m.burn(10),
        "mystical-fire": m.lower(.spAttack),
        "lava-plume": m.burn(30),
        "fiery-dance": m.raise(.spAttack, 1, 50),
        "blaze-kick": m.acc(90).highCrit().burn(10),
        "flamethrower": m.burn(10),
        "heat-wave": m.acc(90).burn(10),
        "inferno": m.acc(50).burn(100),
        "fire-blast": m.acc(85).burn(10),
        "flare-blitz": m.recoil(1.0 / 3).burn(10).thaws(),
        "overheat": m.acc(90).selfDrop((.spAttack, 2)),

        // Water
        "bubble": m.lower(.speed, 1, 10),
        "aqua-jet": m.prio(1),
        "water-pulse": m.confuse(20),
        "bubble-beam": m.lower(.speed, 1, 10),
        "brine": m.power(.brine),
        "aqua-cutter": m.highCrit(),
        "razor-shell": m.acc(95).lower(.defense, 1, 50),
        "waterfall": m.flinch(20),
        "scald": m.burn(30).thaws(),
        "liquidation": m.lower(.defense, 1, 20),
        "aqua-tail": m.acc(90),
        "muddy-water": m.acc(85).lower(.accuracy, 1, 30),
        "crabhammer": m.acc(90).highCrit(),
        "hydro-pump": m.acc(80),
        "hydro-cannon": m.acc(90).special(.recharge),

        // Electric
        "nuzzle": m.par(100),
        "thunder-shock": m.par(10),
        "charge-beam": m.acc(90).raise(.spAttack, 1, 70),
        "shock-wave": m.acc(nil),
        "spark": m.par(30),
        "thunder-fang": m.acc(95).par(10).flinch(10),
        "parabolic-charge": m.drain(0.5),
        "volt-switch": m.special(.uTurn),
        "thunder-punch": m.par(10),
        "discharge": m.par(30),
        "thunderbolt": m.par(10),
        "wild-charge": m.recoil(1.0 / 4),
        "thunder": m.acc(70).par(30).reaches(airborne),
        "volt-tackle": m.recoil(1.0 / 3).par(10),
        "zap-cannon": m.acc(50).par(100),

        // Grass
        "absorb": m.drain(0.5),
        "bullet-seed": m.hits(multi),
        "mega-drain": m.drain(0.5),
        "razor-leaf": m.acc(95).highCrit(),
        "magical-leaf": m.acc(nil),
        "leaf-tornado": m.acc(90).lower(.accuracy, 1, 50),
        "trop-kick": m.lower(.attack),
        "giga-drain": m.drain(0.5),
        "horn-leech": m.drain(0.5),
        "leaf-blade": m.highCrit(),
        "energy-ball": m.lower(.spDefense, 1, 10),
        "solar-beam": m.special(.charge(semiInvulnerable: false, boost: nil)),
        "petal-dance": m.special(.rampage),
        "power-whip": m.acc(85),
        "wood-hammer": m.recoil(1.0 / 3),
        "solar-blade": m.special(.charge(semiInvulnerable: false, boost: nil)),
        "leaf-storm": m.acc(90).selfDrop((.spAttack, 2)),

        // Ice
        "icicle-spear": m.hits(multi),
        "powder-snow": m.frz(10),
        "ice-shard": m.prio(1),
        "icy-wind": m.acc(95).lower(.speed),
        "avalanche": m.prio(-4).power(.revenge),
        "frost-breath": m.acc(90).alwaysCrits(),
        "aurora-beam": m.lower(.attack, 1, 10),
        "ice-fang": m.acc(95).frz(10).flinch(10),
        "freeze-dry": m.frz(10).freezeDry(),
        "ice-punch": m.frz(10),
        "icicle-crash": m.acc(90).flinch(30),
        "ice-beam": m.frz(10),
        "blizzard": m.acc(70).frz(10),

        // Fighting
        "rock-smash": m.lower(.defense, 1, 50),
        "mach-punch": m.prio(1),
        "vacuum-wave": m.prio(1),
        "power-up-punch": m.selfRaise(.attack),
        "karate-chop": m.highCrit(),
        "force-palm": m.par(30),
        "revenge": m.prio(-4).power(.revenge),
        "low-sweep": m.lower(.speed),
        "drain-punch": m.drain(0.5),
        "aura-sphere": m.acc(nil),
        "submission": m.acc(80).recoil(1.0 / 4),
        "sky-uppercut": m.acc(90).reaches(airborne),
        "cross-chop": m.acc(80).highCrit(),
        "dynamic-punch": m.acc(50).confuse(100),
        "hammer-arm": m.acc(90).selfDrop((.speed, 1)),
        "jump-kick": m.acc(95).special(.crashOnMiss),
        "close-combat": m.selfDrop((.defense, 1), (.spDefense, 1)),
        "superpower": m.selfDrop((.attack, 1), (.defense, 1)),
        "focus-blast": m.acc(70).lower(.spDefense, 1, 10),
        "high-jump-kick": m.acc(90).special(.crashOnMiss),

        // Poison
        "smog": m.acc(70).psn(40),
        "acid": m.lower(.spDefense, 1, 10),
        "poison-fang": m.fx(50, .status(.badPoison)),
        "poison-tail": m.highCrit().psn(10),
        "clear-smog": m.special(.clearTargetStats),
        "sludge": m.psn(30),
        "venoshock": m.power(.venoshock),
        "cross-poison": m.highCrit().psn(10),
        "poison-jab": m.psn(30),
        "sludge-bomb": m.psn(30),
        "sludge-wave": m.psn(10),
        "gunk-shot": m.acc(80).psn(30),

        // Ground
        "mud-slap": m.lower(.accuracy),
        "sand-tomb": m.acc(85).special(.binding),
        "bonemerang": m.acc(90).hits(2...2),
        "mud-shot": m.acc(95).lower(.speed),
        "bulldoze": m.lower(.speed),
        "bone-club": m.acc(85).flinch(10),
        "mud-bomb": m.acc(85).lower(.accuracy, 1, 30),
        "scorching-sands": m.burn(30).thaws(),
        "stomping-tantrum": m.power(.stompingTantrum),
        "dig": m.special(.charge(semiInvulnerable: true, boost: nil)),
        "drill-run": m.acc(95).highCrit(),
        "earth-power": m.lower(.spDefense, 1, 10),
        "high-horsepower": m.acc(95),
        "earthquake": m.reaches(["dig": 2]),
        "headlong-rush": m.selfDrop((.defense, 1), (.spDefense, 1)),

        // Flying
        "gust": m.reaches(["fly": 2, "bounce": 2]),
        "dual-wingbeat": m.acc(90).hits(2...2),
        "acrobatics": m.power(.acrobatics),
        "aerial-ace": m.acc(nil),
        "air-cutter": m.acc(95).highCrit(),
        "air-slash": m.acc(95).flinch(30),
        "oblivion-wing": m.drain(0.75),
        "bounce": m.acc(85).par(30).special(.charge(semiInvulnerable: true, boost: nil)),
        "fly": m.acc(95).special(.charge(semiInvulnerable: true, boost: nil)),
        "aeroblast": m.acc(95).highCrit(),
        "hurricane": m.acc(70).confuse(30).reaches(airborne),
        "brave-bird": m.recoil(1.0 / 3),
        "dragon-ascent": m.selfDrop((.defense, 1), (.spDefense, 1)),
        "sky-attack": m.acc(90).highCrit().flinch(30).special(.charge(semiInvulnerable: false, boost: nil)),

        // Psychic
        "confusion": m.confuse(10),
        "psybeam": m.confuse(10),
        "psycho-cut": m.highCrit(),
        "psyshock": m.targetDefense(),
        "zen-headbutt": m.acc(90).flinch(20),
        "psychic": m.lower(.spDefense, 1, 10),
        "extrasensory": m.flinch(10),
        "psystrike": m.targetDefense(),

        // Bug
        "pin-missile": m.acc(95).hits(multi),
        "twineedle": m.hits(2...2).psn(20),
        "fury-cutter": m.acc(95).special(.furyCutter),
        "pounce": m.lower(.speed),
        "struggle-bug": m.lower(.spAttack),
        "silver-wind": m.raiseAll(10),
        "u-turn": m.special(.uTurn),
        "signal-beam": m.confuse(10),
        "leech-life": m.drain(0.5),
        "lunge": m.lower(.attack),
        "bug-buzz": m.lower(.spDefense, 1, 10),
        "attack-order": m.highCrit(),
        "first-impression": m.prio(2).special(.firstTurnOnly),
        "megahorn": m.acc(85),

        // Rock
        "rock-blast": m.acc(90).hits(multi),
        "rollout": m.acc(90).special(.rollout),
        "accelerock": m.prio(1),
        "rock-throw": m.acc(90),
        "smack-down": m.reaches(airborne),
        "rock-tomb": m.acc(95).lower(.speed),
        "ancient-power": m.raiseAll(10),
        "stone-axe": m.acc(90).highCrit(),
        "rock-slide": m.acc(90).flinch(30),
        "stone-edge": m.acc(80).highCrit(),
        "meteor-beam": m.acc(90).special(.charge(semiInvulnerable: false, boost: StatChange(stat: .spAttack, stages: 1))),
        "head-smash": m.acc(80).recoil(1.0 / 2),
        "rock-wrecker": m.acc(90).special(.recharge),

        // Ghost
        "lick": m.par(30),
        "astonish": m.flinch(30),
        "shadow-sneak": m.prio(1),
        "shadow-punch": m.acc(nil),
        "ominous-wind": m.raiseAll(10),
        "infernal-parade": m.burn(30).power(.hex),
        "hex": m.power(.hex),
        "shadow-claw": m.highCrit(),
        "bitter-malice": m.lower(.attack),
        "shadow-ball": m.lower(.spDefense, 1, 20),
        "spirit-shackle": m.special(.trap),
        "shadow-bone": m.lower(.defense, 1, 20),
        "phantom-force": m.special(.charge(semiInvulnerable: true, boost: nil)),
        "shadow-force": m.special(.charge(semiInvulnerable: true, boost: nil)),

        // Dragon
        "twister": m.flinch(20).reaches(["fly": 2, "bounce": 2]),
        "dual-chop": m.acc(90).hits(2...2),
        "scale-shot": m.acc(90).hits(multi).selfDrop((.defense, 1)).selfRaise(.speed),
        "dragon-darts": m.hits(2...2),
        "dragon-breath": m.par(30),
        "dragon-tail": m.acc(90).prio(-6).special(.dragTarget),
        "breaking-swipe": m.lower(.attack),
        "dragon-rush": m.acc(75).flinch(20),
        "spacial-rend": m.acc(95).highCrit(),
        "clanging-scales": m.selfDrop((.defense, 1)),
        "outrage": m.special(.rampage),
        "draco-meteor": m.acc(90).selfDrop((.spAttack, 2)),
        "roar-of-time": m.acc(90).special(.recharge),
        "dragon-energy": m.power(.hpScaled),

        // Dark
        "payback": m.power(.payback),
        "snarl": m.acc(95).lower(.spAttack),
        "bite": m.flinch(30),
        "feint-attack": m.acc(nil),
        "assurance": m.power(.assurance),
        "night-slash": m.highCrit(),
        "sucker-punch": m.prio(1).special(.suckerPunch),
        "lash-out": m.power(.lashOut),
        "crunch": m.lower(.defense, 1, 20),
        "dark-pulse": m.flinch(20),
        "jaw-lock": m.special(.jawLock),
        "darkest-lariat": m.ignoreStages(),
        "night-daze": m.acc(95).lower(.accuracy, 1, 40),
        "fiery-wrath": m.flinch(20),
        "foul-play": m.targetAttack(),

        // Steel
        "bullet-punch": m.prio(1),
        "metal-claw": m.acc(95).raise(.attack, 1, 10),
        "magnet-bomb": m.acc(nil),
        "mirror-shot": m.acc(85).lower(.accuracy, 1, 30),
        "steel-wing": m.acc(90).raise(.defense, 1, 10),
        "smart-strike": m.acc(nil),
        "iron-head": m.flinch(30),
        "flash-cannon": m.lower(.spDefense, 1, 10),
        "anchor-shot": m.special(.trap),
        "meteor-mash": m.acc(90).raise(.attack, 1, 20),
        "iron-tail": m.acc(75).lower(.defense, 1, 30),
        "steel-beam": m.acc(95).special(.halfHPCost),

        // Fairy
        "disarming-voice": m.acc(nil),
        "draining-kiss": m.drain(0.75),
        "spirit-break": m.lower(.spAttack),
        "play-rough": m.acc(90).lower(.attack, 1, 10),
        "strange-steam": m.confuse(20),
        "moonblast": m.lower(.spAttack, 1, 30),
        "fleur-cannon": m.acc(90).selfDrop((.spAttack, 2)),
    ]
}

extension BattleMove {
    /// How this move behaves in battle.
    nonisolated var rules: MoveData { MoveRules.data(for: id) }

    /// What a Pokémon uses when it has nothing else.
    nonisolated static let struggle = BattleMove(id: "struggle", type: "normal", power: 50, physical: true)
}
