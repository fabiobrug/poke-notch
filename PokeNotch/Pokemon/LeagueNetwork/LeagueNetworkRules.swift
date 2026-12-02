//
//  LeagueNetworkRules.swift
//  PokeNotch
//
//  Rules of the Pokémon League Network. The world is suggested, not simulated:
//  League members are records built from the real gym/League rosters, challengers
//  come from templates (trainer class × archetype × species pool), auto-defenses
//  are a quick strength estimate, and everything is paced by timestamps checked on
//  demand. Pure value logic — unit tested.
//

import Foundation

// MARK: - Balance (every number in one place)

nonisolated enum LeagueBalance {
    // PDL
    /// Your gym's type in League battles: its Pokémon get +10% stats and its moves
    /// ×1.2 power (any type may join the team).
    static let typeStatBonus = 0.10
    static let typeMovePower = 1.2

    static let startPDL = 500
    static let promotionPDL = 1000
    static let winPDL = 15
    static let hardWinPDL = 30
    static let lossPDL = 20
    static let hardLossPDL = 40
    /// Where you land after moving up / keeping your seat / moving down.
    static let afterPromotionPDL = 500
    static let afterPermanenceWinPDL = 250
    static let afterDemotionPDL = 500

    // Pace (checked on demand; nothing runs in the background)
    static let arrivalInterval: TimeInterval = 3 * 60 * 60
    /// After a long absence, at most this many challengers are waiting.
    static let maxCatchUpArrivals = 3
    /// The first challenger shows up shortly after you open your gym.
    static let firstArrivalDelay: TimeInterval = 10 * 60
    /// Share of arrivals that you fight by hand (the rest your gym handles).
    static let manualShare = 0.34
    /// Of the manual ones, how many are a rival (when you have one).
    static let rivalShare = 0.5
    static let titleDefenseInterval: TimeInterval = 2 * 24 * 60 * 60
    /// Hand-fought challengers wait this long, then leave (no penalty).
    static let manualWait: TimeInterval = 48 * 60 * 60
    static let maxManualPending = 2
    static let newsInterval: TimeInterval = 2 * 60 * 60
    static let maxCatchUpNews = 2

    // History sizes
    static let maxRecent = 8
    static let maxNews = 10
    static let maxLegacy = 60

    // Team
    static let teamSize = 6

    // Reputation (0–100)
    static let startReputation = 20
    static let reputationWin = 2
    static let reputationHardWin = 4
    static let reputationLoss = 3

    // Difficulty
    static func rankLevelBonus(_ rank: LeagueRank) -> Int {
        switch rank {
        case .gymLeader: 0
        case .eliteFour: 3
        case .champion: 6
        }
    }
    static func rankTraining(_ rank: LeagueRank) -> Double {
        switch rank {
        case .gymLeader: 0
        case .eliteFour: 0.06
        case .champion: 0.12
        }
    }
    /// League members' own training when you challenge their seat.
    static func npcTraining(_ rank: LeagueRank) -> Double { rank == .champion ? 0.25 : 0.15 }
    static let hardLevelBonus = 2
    static let hardTraining = 0.08

    static func pdlDelta(kind: LeagueChallengeKind, won: Bool) -> Int {
        if won { return kind.isHard ? hardWinPDL : winPDL }
        return -(kind.isHard ? hardLossPDL : lossPDL)
    }
}

// MARK: - League members (records, not simulations)

nonisolated struct LeagueNPC: Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let type: String
    let roster: [Int]
    let rank: LeagueRank
    let seat: Int
    let sprite: String
    /// Ranking before world-news drift.
    let baseRating: Int
    /// Their level in the original campaign.
    let baseLevel: Int
}

nonisolated enum LeagueHierarchy {
    /// The region's 8 Gym Leaders, Elite Four and Champion (from the real rosters).
    static func npcs(_ region: GymRegion) -> [LeagueNPC] {
        var out: [LeagueNPC] = []
        for (i, gym) in GymCatalog.gyms(in: region).enumerated() {
            out.append(LeagueNPC(id: "\(region.rawValue)-gym-\(slug(gym.leader))", name: gym.leader, type: gym.type,
                                 roster: gym.roster, rank: .gymLeader, seat: i, sprite: spriteID(gym.leader),
                                 baseRating: 220 + i * 85, baseLevel: gym.level))
        }
        guard let league = LeagueCatalog.league(for: region) else { return out }
        var elite = Array(league.members.dropLast())
        // Galar has three Champion Cup finalists: Mustard fills the fourth seat.
        if elite.count < 4 { elite.append(LeagueMember(name: "Mustard", type: "fighting", roster: [866, 784, 823, 405, 9])) }
        for (i, member) in elite.prefix(4).enumerated() {
            out.append(LeagueNPC(id: "\(region.rawValue)-e4-\(slug(member.name))", name: member.name, type: member.type,
                                 roster: member.roster, rank: .eliteFour, seat: i, sprite: spriteID(member.name),
                                 baseRating: 320 + i * 140, baseLevel: league.level(at: min(i, league.finalStage - 1))))
        }
        let champ = league.champion
        out.append(LeagueNPC(id: "\(region.rawValue)-champion-\(slug(champ.name))", name: champ.name, type: champ.type,
                             roster: champ.roster, rank: .champion, seat: 0, sprite: spriteID(champ.name),
                             baseRating: 1000, baseLevel: league.level(at: league.finalStage)))
        return out
    }

    static func npc(_ id: String, in region: GymRegion) -> LeagueNPC? { npcs(region).first { $0.id == id } }

    /// Showdown sprite id for a named League member ("Lt. Surge" → "ltsurge").
    static func spriteID(_ name: String) -> String {
        let overrides = ["Lorelei": "lorelei-gen3", "Agatha": "agatha-gen3", "Phoebe": "phoebe-gen3",
                         "Drake": "drake-gen3", "Tate & Liza": "tateandliza-gen3"]
        if let o = overrides[name] { return o }
        return slug(name).replacingOccurrences(of: "-", with: "")
    }

    static func slug(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        return String(folded.map { $0.isLetter || $0.isNumber ? $0 : "-" })
            .split(separator: "-").joined(separator: "-")
    }

    /// The seat holder you replace when you found a gym: the leader of the same
    /// type (they hand their gym over), otherwise the region's first gym.
    static func replacedLeader(region: GymRegion, type: String) -> LeagueNPC? {
        let leaders = npcs(region).filter { $0.rank == .gymLeader }
        return leaders.first { $0.type == type } ?? leaders.first
    }

    static func rating(_ npc: LeagueNPC, in state: RegionLeagueState) -> Int {
        npc.baseRating + (state.npcRating[npc.id] ?? 0)
    }

    /// Who sits where right now (you replace one seat holder in your tier).
    static func seats(region: GymRegion, state: RegionLeagueState) -> [LeagueNPC] {
        npcs(region).filter { npc in
            guard state.isFounded else { return true }
            switch state.rank {
            case .gymLeader: return npc.id != state.gym?.replacedLeaderID
            case .eliteFour, .champion: return npc.id != state.displacedNPC
            }
        }
    }

    /// One row of the regional ranking.
    struct Row: Sendable, Equatable {
        let name: String
        let sprite: String
        let type: String
        let rank: LeagueRank
        let rating: Int
        let isPlayer: Bool
    }

    /// Champion, Elite Four, Gym Leaders — each tier sorted by rating, you included.
    static func ranking(region: GymRegion, state: RegionLeagueState, playerName: String,
                        playerSprite: String) -> [Row] {
        var rows = seats(region: region, state: state).map {
            Row(name: $0.name, sprite: $0.sprite, type: $0.type, rank: $0.rank, rating: rating($0, in: state), isPlayer: false)
        }
        if let gym = state.gym {
            rows.append(Row(name: playerName, sprite: playerSprite, type: state.rank == .champion ? "" : gym.type,
                            rank: state.rank, rating: state.rank == .champion ? 1000 + state.pdl : state.pdl, isPlayer: true))
        }
        return rows.sorted { a, b in
            a.rank != b.rank ? a.rank > b.rank : (a.rating != b.rating ? a.rating > b.rating : !b.isPlayer)
        }
    }

    /// Your place in the region (1 = Champion).
    static func position(region: GymRegion, state: RegionLeagueState) -> Int? {
        ranking(region: region, state: state, playerName: "", playerSprite: "").firstIndex(where: \.isPlayer).map { $0 + 1 }
    }

    /// The seat you'd fight for in a promotion battle.
    static func promotionTarget(region: GymRegion, state: RegionLeagueState) -> LeagueNPC? {
        switch state.rank {
        case .gymLeader:
            return seats(region: region, state: state).filter { $0.rank == .eliteFour }
                .min { rating($0, in: state) < rating($1, in: state) }
        case .eliteFour:
            return seats(region: region, state: state).first { $0.rank == .champion }
        case .champion:
            return nil
        }
    }
}

// MARK: - Species pool (fully evolved, non-legendary; types and roles known offline)

nonisolated struct PoolMon: Sendable, Equatable {
    enum Role: Sendable { case attacker, tank, fast, status }
    let id: Int
    let types: [String]
    let role: Role
}

nonisolated enum LeaguePool {
    private static func p(_ id: Int, _ types: [String], _ role: PoolMon.Role) -> PoolMon { PoolMon(id: id, types: types, role: role) }

    static let all: [PoolMon] = [
        // Normal
        p(128, ["normal"], .attacker), p(143, ["normal"], .tank), p(289, ["normal"], .attacker),
        p(242, ["normal"], .tank), p(217, ["normal"], .attacker), p(335, ["normal"], .fast),
        p(474, ["normal"], .attacker), p(233, ["normal"], .tank), p(573, ["normal"], .fast),
        p(203, ["normal", "psychic"], .status), p(18, ["normal", "flying"], .fast),
        p(22, ["normal", "flying"], .fast), p(277, ["normal", "flying"], .fast), p(398, ["normal", "flying"], .attacker),
        // Fire
        p(6, ["fire", "flying"], .attacker), p(59, ["fire"], .attacker), p(157, ["fire"], .fast),
        p(257, ["fire", "fighting"], .attacker), p(392, ["fire", "fighting"], .fast), p(467, ["fire"], .attacker),
        p(324, ["fire"], .tank), p(815, ["fire"], .fast), p(851, ["fire", "bug"], .attacker),
        p(229, ["dark", "fire"], .fast), p(727, ["fire", "dark"], .tank), p(663, ["fire", "flying"], .fast),
        p(609, ["ghost", "fire"], .attacker), p(637, ["bug", "fire"], .attacker),
        // Water
        p(9, ["water"], .tank), p(130, ["water", "flying"], .attacker), p(131, ["water", "ice"], .tank),
        p(134, ["water"], .tank), p(160, ["water"], .attacker), p(260, ["water", "ground"], .tank),
        p(350, ["water"], .status), p(230, ["water", "dragon"], .attacker), p(121, ["water", "psychic"], .fast),
        p(593, ["water", "ghost"], .status), p(658, ["water", "dark"], .fast), p(748, ["poison", "water"], .status),
        p(186, ["water"], .status), p(272, ["water", "grass"], .tank), p(184, ["water", "fairy"], .attacker),
        // Grass
        p(3, ["grass", "poison"], .status), p(254, ["grass"], .fast), p(389, ["grass", "ground"], .tank),
        p(407, ["grass", "poison"], .status), p(470, ["grass"], .attacker), p(497, ["grass"], .fast),
        p(465, ["grass"], .tank), p(591, ["grass", "poison"], .status), p(286, ["grass", "fighting"], .attacker),
        p(724, ["grass", "ghost"], .attacker), p(812, ["grass"], .attacker),
        // Electric
        p(26, ["electric"], .fast), p(135, ["electric"], .fast), p(181, ["electric"], .tank),
        p(405, ["electric"], .attacker), p(466, ["electric"], .attacker), p(462, ["electric", "steel"], .attacker),
        p(479, ["electric", "ghost"], .status), p(604, ["electric"], .attacker), p(596, ["bug", "electric"], .fast),
        p(738, ["bug", "electric"], .attacker), p(849, ["electric", "poison"], .attacker),
        // Ice
        p(91, ["water", "ice"], .attacker), p(124, ["ice", "psychic"], .status), p(362, ["ice"], .tank),
        p(365, ["ice", "water"], .tank), p(461, ["dark", "ice"], .fast), p(471, ["ice"], .attacker),
        p(473, ["ice", "ground"], .attacker), p(478, ["ice", "ghost"], .fast), p(614, ["ice"], .attacker),
        p(713, ["ice"], .tank), p(87, ["water", "ice"], .tank),
        // Fighting
        p(68, ["fighting"], .attacker), p(106, ["fighting"], .attacker), p(107, ["fighting"], .attacker),
        p(237, ["fighting"], .tank), p(297, ["fighting"], .tank), p(448, ["fighting", "steel"], .fast),
        p(534, ["fighting"], .attacker), p(475, ["psychic", "fighting"], .attacker), p(62, ["water", "fighting"], .tank),
        p(701, ["fighting", "flying"], .fast), p(766, ["fighting"], .attacker),
        // Poison
        p(89, ["poison"], .tank), p(110, ["poison"], .status), p(169, ["poison", "flying"], .fast),
        p(454, ["poison", "fighting"], .status), p(435, ["poison", "dark"], .status), p(452, ["poison", "dark"], .tank),
        p(45, ["grass", "poison"], .status), p(73, ["water", "poison"], .status), p(34, ["poison", "ground"], .attacker),
        p(31, ["poison", "ground"], .tank), p(94, ["ghost", "poison"], .fast), p(49, ["bug", "poison"], .status),
        // Ground
        p(76, ["rock", "ground"], .tank), p(112, ["ground", "rock"], .attacker), p(464, ["ground", "rock"], .attacker),
        p(445, ["dragon", "ground"], .fast), p(450, ["ground"], .tank), p(472, ["ground", "flying"], .status),
        p(530, ["ground", "steel"], .attacker), p(51, ["ground"], .fast), p(330, ["ground", "dragon"], .fast),
        p(195, ["water", "ground"], .tank), p(623, ["ground", "ghost"], .attacker), p(553, ["ground", "dark"], .attacker),
        // Flying
        p(142, ["rock", "flying"], .fast), p(227, ["steel", "flying"], .tank), p(334, ["dragon", "flying"], .tank),
        p(468, ["fairy", "flying"], .status), p(823, ["flying", "steel"], .tank), p(430, ["dark", "flying"], .attacker),
        p(178, ["psychic", "flying"], .status), p(123, ["bug", "flying"], .fast), p(469, ["bug", "flying"], .fast),
        // Psychic
        p(65, ["psychic"], .fast), p(196, ["psychic"], .fast), p(282, ["psychic", "fairy"], .attacker),
        p(80, ["water", "psychic"], .tank), p(376, ["steel", "psychic"], .attacker), p(576, ["psychic"], .status),
        p(579, ["psychic"], .tank), p(437, ["steel", "psychic"], .tank), p(122, ["psychic", "fairy"], .status),
        // Bug
        p(212, ["bug", "steel"], .attacker), p(214, ["bug", "fighting"], .attacker), p(127, ["bug"], .attacker),
        p(291, ["bug", "flying"], .fast), p(617, ["bug"], .fast), p(589, ["bug", "steel"], .tank),
        p(768, ["bug", "water"], .tank),
        // Rock
        p(248, ["rock", "dark"], .attacker), p(306, ["steel", "rock"], .tank), p(409, ["rock"], .attacker),
        p(411, ["rock", "steel"], .tank), p(526, ["rock"], .tank), p(565, ["water", "rock"], .tank),
        p(141, ["rock", "water"], .fast), p(139, ["rock", "water"], .status),
        // Ghost
        p(429, ["ghost"], .status), p(477, ["ghost"], .tank), p(354, ["ghost"], .attacker),
        p(778, ["ghost", "fairy"], .attacker), p(887, ["dragon", "ghost"], .fast), p(711, ["ghost", "grass"], .tank),
        p(302, ["dark", "ghost"], .status), p(563, ["ghost"], .tank), p(681, ["steel", "ghost"], .status),
        // Dragon
        p(149, ["dragon", "flying"], .attacker), p(373, ["dragon", "flying"], .attacker), p(635, ["dark", "dragon"], .attacker),
        p(612, ["dragon"], .attacker), p(706, ["dragon"], .tank), p(784, ["dragon", "fighting"], .tank),
        // Dark
        p(197, ["dark"], .tank), p(359, ["dark"], .fast), p(571, ["dark"], .fast), p(625, ["dark", "steel"], .attacker),
        p(262, ["dark"], .attacker),
        // Steel
        p(208, ["steel", "ground"], .tank), p(303, ["steel", "fairy"], .attacker),
        // Fairy
        p(36, ["fairy"], .status), p(700, ["fairy"], .tank), p(210, ["fairy"], .attacker), p(858, ["psychic", "fairy"], .status),
        p(683, ["fairy"], .tank), p(869, ["fairy"], .tank),
    ]

    static let byID: [Int: PoolMon] = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    static func types(of id: Int) -> [String]? { byID[id]?.types }

    /// Types whose attacks are super effective against `type`.
    static func counters(of type: String) -> [String] {
        TypeChart.allTypes.filter { TypeChart.effectiveness(attack: $0, defender: [type]) > 1 }
    }
}

// MARK: - Challengers

nonisolated enum LeagueChallengers {
    /// Never a rival's name: those belong to one person (RivalCast).
    static let names = ["Sol", "Dante", "Bruno", "Aiko", "Teo", "Nadia", "Hugo", "Ines", "Ravi", "Selma", "Luca", "Noor",
                        "Elena", "Davi", "Kenji", "Paula", "Omar", "Rhea", "Tomás", "Igor", "Maya", "Caio", "Vera", "Akira",
                        "Rosa", "Nico", "Bia", "Otto", "Lena", "Ivo"]

    /// Picks `count` distinct species for an archetype from the pool.
    static func pickTeam(archetype: ChallengerArchetype, gymType: String, favoredType: String?, count: Int,
                         lastSpeciesID: Int, rng: inout SeededGenerator) -> [Int] {
        let pool = LeaguePool.all.filter { $0.id <= lastSpeciesID }
        guard !pool.isEmpty else { return [19] }
        let counters = Set(LeaguePool.counters(of: gymType))
        func fits(_ m: PoolMon) -> Bool {
            if let favoredType, m.types.contains(favoredType) { return true }
            switch archetype {
            case .offensive: return m.role == .attacker
            case .defensive: return m.role == .tank
            case .speed: return m.role == .fast
            case .status: return m.role == .status
            case .counter: return !counters.isDisjoint(with: m.types)
            case .balanced: return true
            }
        }
        let themed = pool.filter(fits)
        var picks: [Int] = []
        var guardCount = 0
        while picks.count < min(count, pool.count), guardCount < 200 {
            guardCount += 1
            // Mostly on-theme (about three in four), the rest anything.
            let source = (!themed.isEmpty && rng.next() % 4 != 0) ? themed : pool
            let id = source[Int(rng.next() % UInt64(source.count))].id
            if !picks.contains(id) { picks.append(id) }
        }
        return picks
    }

    static func teamSize(rank: LeagueRank, kind: LeagueChallengeKind) -> Int {
        let base: Int = switch rank {
        case .gymLeader: 3
        case .eliteFour: 4
        case .champion: 5
        }
        return min(LeagueBalance.teamSize, base + (kind.isHard ? 1 : 0))
    }

    /// 1–5: one for showing up, up to two for levels above yours, up to two for
    /// training, one for big stakes.
    static func stars(levelEdge: Int, training: Double, kind: LeagueChallengeKind) -> Int {
        let s = 1 + min(2, max(0, levelEdge) / 3) + min(2, Int((training + 0.001) / 0.1)) + (kind.isHard ? 1 : 0)
        return min(5, max(1, s))
    }

    /// A challenger for your gym. `teamLevel` is your party's average level.
    static func make(kind: LeagueChallengeKind, rank: LeagueRank, gymType: String, teamLevel: Int,
                     rival: LeagueRival?, lastSpeciesID: Int, seed: UInt64, now: Date = Date()) -> LeagueFoe {
        var rng = SeededGenerator(seed: seed)
        let archetype = rival?.archetype
            ?? ChallengerArchetype.allCases[Int(rng.next() % UInt64(ChallengerArchetype.allCases.count))]
        var size = teamSize(rank: rank, kind: kind)
        var levelBonus = LeagueBalance.rankLevelBonus(rank) + (kind.isHard ? LeagueBalance.hardLevelBonus : 0)
        var training = LeagueBalance.rankTraining(rank) + (kind.isHard ? LeagueBalance.hardTraining : 0)
        if let rival {
            // Each meeting they come back stronger.
            size = min(LeagueBalance.teamSize, 3 + min(3, rival.meetings))
            levelBonus += min(6, rival.meetings)
            training += min(0.15, 0.03 * Double(rival.meetings))
        }
        // A rival always brings their own team, with their partner last.
        let own = RivalCast.character(rival?.id).map { RivalRules.team($0, size: size, lastSpeciesID: lastSpeciesID) } ?? []
        let ids = !own.isEmpty ? own : pickTeam(archetype: archetype, gymType: gymType, favoredType: rival?.favoredType,
                                                count: size, lastSpeciesID: lastSpeciesID, rng: &rng)
        let team = ids.map { id -> FoeMon in
            let jitter = id == own.last ? 0 : -Int(rng.next() % 3)   // −2…0
            return FoeMon(species: id, level: min(100, max(5, teamLevel + levelBonus + jitter)))
        }
        let level = team.map(\.level).max() ?? teamLevel
        let stars = stars(levelEdge: level - teamLevel, training: training, kind: kind)

        if let rival {
            return LeagueFoe(name: rival.name, title: "Rival", sprite: rival.look, archetype: archetype, team: team,
                             training: training, stars: stars, line: "\(rival.name) wants to battle you.", rivalID: rival.id)
        }
        let trainerClass = TrainerCatalog.classes[Int(rng.next() % UInt64(TrainerCatalog.classes.count))]
        let name = names[Int(rng.next() % UInt64(names.count))]
        let title = kind == .title ? "Challenger" : trainerClass.title
        let line: String = switch kind {
        case .title: "\(name) has fought through the whole League and wants your title. \(archetype.blurb(gymType: gymType))"
        case .permanence: "\(name) is after your seat. Lose this one and you step down."
        default: archetype.blurb(gymType: gymType)
        }
        return LeagueFoe(name: name, title: title, sprite: trainerClass.sprite, archetype: archetype, team: team,
                         training: training, stars: stars, line: line)
    }

    /// A League member defending their seat in your promotion battle.
    static func seatHolder(_ npc: LeagueNPC, teamLevel: Int) -> LeagueFoe {
        let level = min(100, max(npc.baseLevel, teamLevel + LeagueBalance.rankLevelBonus(npc.rank) + 2))
        let line = npc.rank == .champion
            ? "\(npc.name) has held the title for a long time. Beat them and the region is yours."
            : "\(npc.name) of the Elite Four won't give up their seat without a fight."
        return LeagueFoe(name: npc.name, title: npc.rank.title, sprite: npc.sprite, archetype: .balanced,
                         team: npc.roster.map { FoeMon(species: $0, level: level) },
                         training: LeagueBalance.npcTraining(npc.rank), stars: 5, line: line, npcID: npc.id)
    }
}

// MARK: - Automatic defenses (a quick estimate, not a turn-by-turn battle)

nonisolated struct StrengthMon: Sendable, Equatable {
    let name: String
    let level: Int
    let types: [String]
    let stats: BattleStats
    /// Extra hitting power (your gym's type bonus on its moves).
    var offenceBoost = 1.0
}

/// Your gym's type bonus in League battles: Pokémon of that type get stronger
/// stats, and moves of that type hit harder — whoever uses them. A better battle
/// floor (`floor`, 0…3) makes both a little stronger.
nonisolated enum LeagueTypeBonus {
    static func statBonus(floor: Int) -> Double { LeagueBalance.typeStatBonus + GymBuilding.floorStats[min(3, max(0, floor))] }
    static func movePower(floor: Int) -> Double { LeagueBalance.typeMovePower + GymBuilding.floorMoves[min(3, max(0, floor))] }

    static func applies(to types: [String], gymType: String?) -> Bool {
        guard let gymType else { return false }
        return types.contains(gymType)
    }

    /// +10% to every stat for a Pokémon of your type.
    static func stats(_ s: BattleStats, types: [String], gymType: String?, floor: Int = 0) -> BattleStats {
        guard applies(to: types, gymType: gymType) else { return s }
        let k = 1 + statBonus(floor: floor)
        func up(_ v: Int) -> Int { Int((Double(v) * k).rounded()) }
        return BattleStats(maxHP: up(s.maxHP), attack: up(s.attack), defense: up(s.defense),
                           spAttack: up(s.spAttack), spDefense: up(s.spDefense), speed: up(s.speed))
    }

    /// Moves of your type at ×1.2 power.
    static func moves(_ moves: [BattleMove], gymType: String?, floor: Int = 0) -> [BattleMove] {
        guard let gymType else { return moves }
        return moves.map { m in
            m.type == gymType
                ? BattleMove(id: m.id, type: m.type, power: Int((Double(m.power) * movePower(floor: floor)).rounded()),
                             physical: m.physical)
                : m
        }
    }

    /// A fighter with the bonus applied (unchanged when nothing applies).
    static func boosted(_ c: Combatant, gymType: String?, floor: Int = 0) -> Combatant {
        let fits = applies(to: c.types, gymType: gymType)
        let boostedMoves = moves(c.moves, gymType: gymType, floor: floor)
        guard fits || boostedMoves != c.moves else { return c }
        return Combatant(id: c.id, name: c.name, types: c.types, level: c.level,
                         stats: stats(c.stats, types: c.types, gymType: gymType, floor: floor),
                         spritePath: c.spritePath, moves: boostedMoves, mega: c.mega)
    }

    /// For the automatic defense estimate: a Pokémon of your type mostly attacks
    /// with your type (its same-type moves), so its hits count ×1.2.
    static func strength(_ m: StrengthMon, gymType: String?, floor: Int = 0) -> StrengthMon {
        guard applies(to: m.types, gymType: gymType) else { return m }
        var out = StrengthMon(name: m.name, level: m.level, types: m.types,
                              stats: stats(m.stats, types: m.types, gymType: gymType, floor: floor))
        out.offenceBoost = movePower(floor: floor)
        return out
    }
}

nonisolated enum AutoBattle {
    enum Reason: Sendable, Equatable {
        case typeEdge, typeTrouble, levelEdge, levelGap, outnumbered, numbers, close
        /// Your gym trainers turned a fight your team was losing.
        case crew

        /// For the fight record.
        var short: String {
            switch self {
            case .typeEdge: "by type matchup"
            case .typeTrouble: "their types won it"
            case .levelEdge: "by strength"
            case .levelGap: "they were stronger"
            case .outnumbered: "outnumbered"
            case .numbers: "by numbers"
            case .close: "down to the last"
            case .crew: "saved by your gym trainers"
            }
        }
    }

    struct Outcome: Sendable, Equatable {
        let won: Bool
        let chance: Double
        let reason: Reason
    }

    /// Rough battle power: offence × bulk, nudged by speed.
    static func power(_ m: StrengthMon) -> Double {
        let s = m.stats
        let offence = Double(max(s.attack, s.spAttack)) * m.offenceBoost
        let bulk = Double(s.maxHP) * Double(s.defense + s.spDefense) / 2
        return (offence * bulk).squareRoot() * (1 + Double(s.speed) / 600)
    }

    /// Average type pressure of `a` on `b` vs. the reverse (1 = even).
    static func matchup(_ a: [StrengthMon], _ b: [StrengthMon]) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 1 }
        func pressure(_ x: [StrengthMon], _ y: [StrengthMon]) -> Double {
            var total = 0.0
            for m in x {
                for t in y {
                    total += m.types.map { TypeChart.effectiveness(attack: $0, defender: t.types) }.max() ?? 1
                }
            }
            return total / Double(x.count * y.count)
        }
        return min(2.5, max(0.4, pressure(a, b) / max(0.25, pressure(b, a))))
    }

    static func winChance(player: [StrengthMon], foe: [StrengthMon]) -> Double {
        guard !player.isEmpty else { return 0 }
        guard !foe.isEmpty else { return 1 }
        let p = player.reduce(0) { $0 + power($1) }
        let f = foe.reduce(0) { $0 + power($1) }
        let ratio = (p / max(1, f)) * matchup(player, foe).squareRoot()
        return 1 / (1 + pow(ratio, -4))
    }

    /// `help` (0…1): the share of losing fights your gym trainers turn around.
    static func resolve(player: [StrengthMon], foe: [StrengthMon], roll: Double, help: Double = 0) -> Outcome {
        let alone = winChance(player: player, foe: foe)
        let chance = player.isEmpty ? 0 : alone + (1 - alone) * help
        let won = roll < chance
        if won, roll >= alone { return Outcome(won: true, chance: chance, reason: .crew) }
        let edge = matchup(player, foe)
        let levelDiff = (player.map(\.level).max() ?? 0) - (foe.map(\.level).max() ?? 0)
        let reason: Reason
        if abs(chance - 0.5) < 0.12 { reason = .close }
        else if won {
            reason = edge > 1.2 ? .typeEdge : (levelDiff > 2 ? .levelEdge : (player.count > foe.count ? .numbers : .close))
        } else {
            reason = edge < 0.85 ? .typeTrouble : (levelDiff < -2 ? .levelGap : (foe.count > player.count ? .outnumbered : .close))
        }
        return Outcome(won: won, chance: chance, reason: reason)
    }

    /// A short, honest account (no invented turn-by-turn).
    static func summary(_ outcome: Outcome, foe: LeagueFoe, ace: String?, gymName: String, delta: Int) -> String {
        let who = foe.fullName
        let lead = ace.map { "Your \($0) led the defense" } ?? "Your team held the gym"
        let why: String = switch outcome.reason {
        case .typeEdge: "your type matchups decided it"
        case .levelEdge: "your Pokémon were simply stronger"
        case .numbers: "your deeper team outlasted them"
        case .typeTrouble: "their types hit your team hard"
        case .levelGap: "their Pokémon were stronger"
        case .outnumbered: "they brought more Pokémon"
        case .close: "it came down to the last Pokémon"
        case .crew: "your gym trainers wore them down"
        }
        let pdl = delta >= 0 ? "+\(delta)" : "\(delta)"
        return outcome.won
            ? "\(who) challenged \(gymName). \(lead) — \(why). Defended! \(pdl) PDL."
            : "\(who) beat \(gymName): \(why). They earned your badge. \(pdl) PDL."
    }
}

// MARK: - Pace (timestamps only)

nonisolated enum LeagueSchedule {
    /// How many intervals passed since `last`, capped (a long absence never floods you).
    static func due(last: Date?, now: Date, interval: TimeInterval, cap: Int) -> Int {
        guard let last else { return 0 }
        let n = Int(now.timeIntervalSince(last) / interval)
        return min(cap, max(0, n))
    }
}

// MARK: - World news (suggested, not simulated)

nonisolated struct WorldNews: Sendable, Equatable {
    let text: String
    /// A League member's ranking moves (the ranking screen shows it).
    var ratingChange: (id: String, delta: Int)?
    /// A rival starts training to come back (they're next).
    var rivalReturning: String?
    /// A rival had a fight of their own (their record shows it).
    var rivalResult: (id: String, won: Bool)?

    static func == (a: WorldNews, b: WorldNews) -> Bool {
        a.text == b.text && a.ratingChange?.id == b.ratingChange?.id && a.ratingChange?.delta == b.ratingChange?.delta
            && a.rivalReturning == b.rivalReturning && a.rivalResult?.id == b.rivalResult?.id
            && a.rivalResult?.won == b.rivalResult?.won
    }

    /// One piece of news for a region. Only claims what it also changes.
    static func make(region: GymRegion, state: RegionLeagueState, rivals: [LeagueRival], seed: UInt64) -> WorldNews {
        var rng = SeededGenerator(seed: seed)
        func pick<T>(_ xs: [T]) -> T { xs[Int(rng.next() % UInt64(xs.count))] }
        let seats = LeagueHierarchy.seats(region: region, state: state)
        let leaders = seats.filter { $0.rank == .gymLeader }
        let elite = seats.filter { $0.rank == .eliteFour }
        let nth = ["second", "third", "fourth", "fifth", "sixth", "seventh"]
        let town = region.name

        switch rng.next() % 9 {
        case 0:
            return WorldNews(text: "A young trainer in \(town) earned their \(pick(nth)) badge.")
        case 1 where !leaders.isEmpty:
            let npc = pick(leaders)
            let up = Int(rng.next() % 30) + 15
            return WorldNews(text: "\(npc.name)'s gym is on a winning streak and climbed the \(town) ranking.",
                             ratingChange: (npc.id, up))
        case 2 where !leaders.isEmpty:
            let npc = pick(leaders)
            let down = -(Int(rng.next() % 25) + 10)
            return WorldNews(text: "A challenger took a badge from \(npc.name). Their ranking slipped.",
                             ratingChange: (npc.id, down))
        case 3 where !elite.isEmpty:
            let npc = pick(elite)
            return WorldNews(text: "\(npc.name) of the Elite Four was seen training \(npc.type.capitalized) Pokémon in the mountains.")
        case 4 where state.isFounded:
            return WorldNews(text: state.reputation >= 50
                             ? "Trainers all over \(town) are talking about your gym."
                             : "Word about your gym is starting to spread around \(town).")
        case 5 where !rivals.isEmpty:
            let rival = pick(rivals)
            if rival.meetings > 0, rng.next() % 2 == 0 {
                let won = Double(rng.next() % 1_000) / 1_000 < RivalRules.winChance(rival)
                let place = pick(GymRegion.allCases).name
                let record = won ? "\(rival.careerWins + 1)–\(rival.careerLosses)" : "\(rival.careerWins)–\(rival.careerLosses + 1)"
                return WorldNews(text: "Your rival \(rival.name) \(won ? "won" : "lost") a battle in \(place). Record: \(record).",
                                 rivalResult: (rival.id, won))
            }
            if rival.meetings > 0 && !rival.returning {
                return WorldNews(text: "\(rival.name) is training hard to challenge you again.", rivalReturning: rival.id)
            }
            return WorldNews(text: "A trainer was seen training near the \(town) League.")
        case 6:
            return WorldNews(text: "A trainer from \(town) is closing in on the Elite Four.")
        case 7 where state.isFounded:
            return WorldNews(text: "A challenger was seen training near your gym.")
        default:
            return WorldNews(text: "The \(town) League is busier than ever this week.")
        }
    }
}

// MARK: - Your gym's look

/// Your gym's scenery: pixel-art backgrounds (see GymBackdropArt). Raw values
/// are saved; each keeps the spirit of the drawn look it replaced.
nonisolated enum GymLook: Int, CaseIterable, Sendable {
    case city, cave, meadow, mountain, forest, beach, iceCave, darkCave, river, thunderPlains, volcano, deepSea,
         desert, route

    var name: String {
        switch self {
        case .city: "City"
        case .cave: "Cave"
        case .meadow: "Meadow"
        case .mountain: "Mountain"
        case .forest: "Forest"
        case .beach: "Beach"
        case .iceCave: "Ice Cave"
        case .darkCave: "Dark Cave"
        case .river: "River"
        case .thunderPlains: "Thunder Plains"
        case .volcano: "Volcano"
        case .deepSea: "Deep Sea"
        case .desert: "Desert"
        case .route: "Route"
        }
    }

    /// The background (Pokémon Showdown path, see GymBackdropArt).
    var art: String {
        switch self {
        case .city: "fx/bg-city.png"
        case .cave: "fx/bg-earthycave.png"
        case .meadow: "fx/bg-meadow.png"
        case .mountain: "fx/bg-mountain.png"
        case .forest: "fx/bg-forest.png"
        case .beach: "fx/bg-beach.png"
        case .iceCave: "fx/bg-icecave.png"
        case .darkCave: "fx/bg-dampcave.png"
        case .river: "fx/bg-river.png"
        case .thunderPlains: "fx/bg-thunderplains.png"
        case .volcano: "fx/bg-volcanocave.png"
        case .deepSea: "fx/bg-deepsea.png"
        case .desert: "fx/bg-desert.png"
        case .route: "fx/bg-route.png"
        }
    }

    /// The scenery that suits a type (what a new gym starts with).
    static func suggested(for type: String) -> GymLook {
        switch type {
        case "fire": .volcano
        case "water": .beach
        case "grass": .forest
        case "electric": .thunderPlains
        case "ice": .iceCave
        case "fighting", "dragon": .mountain
        case "poison", "ghost", "dark": .darkCave
        case "ground": .desert
        case "flying", "fairy": .meadow
        case "bug": .route
        case "rock": .cave
        default: .city
        }
    }
}

/// Your Elite Four room (tinted with your type's color).
nonisolated enum EliteRoomLook: Int, CaseIterable, Sendable {
    case arena, crystal, library

    var name: String {
        switch self {
        case .arena: "League Arena"
        case .crystal: "Crystal Hall"
        case .library: "Library"
        }
    }

    var art: String {
        switch self {
        case .arena: "sprites/gen6bgs/bg-elite4drake.jpg"
        case .crystal: "sprites/gen6bgs/bg-leaderwallace.jpg"
        case .library: "sprites/gen6bgs/bg-library.jpg"
        }
    }
}

/// The Champion's room.
nonisolated enum ChampionRoomLook: Int, CaseIterable, Sendable {
    case skyPillar, plaza, nightCity, openSea

    var name: String {
        switch self {
        case .skyPillar: "Sky Pillar"
        case .plaza: "Grand Plaza"
        case .nightCity: "Night City"
        case .openSea: "Open Sea"
        }
    }

    var art: String {
        switch self {
        case .skyPillar: "sprites/gen6bgs/bg-skypillar.jpg"
        case .plaza: "sprites/gen6bgs/bg-aquacordetown.jpg"
        case .nightCity: "sprites/gen6bgs/bg-darkcity.jpg"
        case .openSea: "sprites/gen6bgs/bg-orassea.jpg"
        }
    }
}

/// Your badge's color: the artwork's own, or recolored in one metal / gem.
nonisolated enum BadgeTint: Int, CaseIterable, Sendable {
    case original, gold, silver, bronze, ruby, sapphire, emerald, amethyst, pearl, onyx

    var name: String {
        switch self {
        case .original: "Original"
        case .gold: "Gold"
        case .silver: "Silver"
        case .bronze: "Bronze"
        case .ruby: "Ruby"
        case .sapphire: "Sapphire"
        case .emerald: "Emerald"
        case .amethyst: "Amethyst"
        case .pearl: "Pearl"
        case .onyx: "Onyx"
        }
    }

    /// RGB the artwork is recolored with (nil = untouched).
    var hex: UInt32? {
        switch self {
        case .original: nil
        case .gold: 0xF2C94C
        case .silver: 0xD3DAE3
        case .bronze: 0xD08B4E
        case .ruby: 0xF0566A
        case .sapphire: 0x5B8CF0
        case .emerald: 0x4FD08B
        case .amethyst: 0xB77CF0
        case .pearl: 0xF6D6E8
        case .onyx: 0x7A7F8C
        }
    }
}

nonisolated enum GymPresets {
    /// Badge shapes to pick from (official badge art ids).
    static let badgeArts = [1, 2, 3, 4, 5, 6, 7, 8, 9, 12, 14, 16, 17, 20, 25, 28, 33, 36, 43, 47, 51, 57, 70, 74]

    static func badgeName(for type: String) -> String {
        let names = ["normal": "Plain", "fire": "Ember", "water": "Tide", "grass": "Sprout", "electric": "Spark",
                     "ice": "Frost", "fighting": "Fist", "poison": "Venom", "ground": "Quake", "flying": "Gale",
                     "psychic": "Mind", "bug": "Swarm", "rock": "Crag", "ghost": "Phantom", "dragon": "Wyrm",
                     "dark": "Shade", "steel": "Alloy", "fairy": "Charm"]
        return "\(names[type] ?? "League") Badge"
    }

    static func gymName(trainer: String, type: String) -> String {
        "\(trainer)'s \(type.capitalized) Gym"
    }

    /// Longest epithet / battle line you can type.
    static let maxTitle = 24
    static let maxLine = 70

    /// What a Leader of this type says when a battle starts (used when you leave yours empty).
    static func introLine(type: String) -> String {
        let lines = ["normal": "Simple moves, perfect form. Show me yours!",
                     "fire": "My Fire Pokémon burn hotter than ever. Ready?",
                     "water": "Let's see if you can stay afloat!",
                     "grass": "My garden bites back. Let's begin!",
                     "electric": "Feel that spark? That's my team, charged up!",
                     "ice": "Hope you brought a coat. It's freezing in here!",
                     "fighting": "No tricks, just guts. Fight me!",
                     "poison": "One touch is all it takes. Shall we?",
                     "ground": "Plant your feet. This battle will shake you.",
                     "flying": "My team rules the skies. Look up!",
                     "psychic": "I already know how this ends. Begin!",
                     "bug": "Small Pokémon, big surprises. Let's go!",
                     "rock": "Solid as a mountain. Try to move me!",
                     "ghost": "Welcome... you won't leave the same.",
                     "dragon": "Only the strong face dragons. Are you strong?",
                     "dark": "Play fair? Not in my house.",
                     "steel": "Nothing gets through steel. Prove me wrong!",
                     "fairy": "Cute isn't weak. You'll learn that today!"]
        return lines[type] ?? "Let's see what you've got!"
    }

    static func winLine(type: String) -> String { "Come back when you're stronger!" }
    static func loseLine(type: String) -> String { "Well fought. You've earned my respect." }
}
