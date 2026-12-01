//
//  LeagueNetworkModel.swift
//  PokeNotch
//
//  Saved state of the Pokémon League Network (the post-League endgame): per region
//  your gym, rank, PDL, defense team, record, pending challengers and news; plus
//  your rivals and your legacy. A handful of small records in extras.json — no
//  simulation state. Every decoder is tolerant so old saves always load.
//

import Foundation

nonisolated enum LeagueRank: String, Codable, Sendable, CaseIterable, Comparable {
    case gymLeader, eliteFour, champion

    var title: String {
        switch self {
        case .gymLeader: "Gym Leader"
        case .eliteFour: "Elite Four"
        case .champion: "Champion"
        }
    }

    var order: Int {
        switch self {
        case .gymLeader: 0
        case .eliteFour: 1
        case .champion: 2
        }
    }

    var next: LeagueRank? {
        switch self {
        case .gymLeader: .eliteFour
        case .eliteFour: .champion
        case .champion: nil
        }
    }

    var previous: LeagueRank? {
        switch self {
        case .gymLeader: nil
        case .eliteFour: .gymLeader
        case .champion: .eliteFour
        }
    }

    /// Leaders and the Elite Four battle with one type; the Champion with any.
    var isMonotype: Bool { self != .champion }

    static func < (a: LeagueRank, b: LeagueRank) -> Bool { a.order < b.order }
}

nonisolated enum LeagueChallengeKind: String, Codable, Sendable {
    /// Resolved automatically by your gym (no battle screen).
    case regular
    /// A strong challenger, a returning rival or a title challenger: fought by hand.
    case tough, rival, title
    /// Rank changes: a real battle against the seat's holder / to keep your seat.
    case promotion, permanence

    var isManual: Bool { self != .regular }
    /// Big stakes: ±30 / −40 PDL.
    var isHard: Bool { self != .regular }

    var label: String {
        switch self {
        case .regular: "Challenger"
        case .tough: "Strong challenger"
        case .rival: "Rival"
        case .title: "Title challenger"
        case .promotion: "Promotion battle"
        case .permanence: "Seat on the line"
        }
    }
}

nonisolated enum ChallengerArchetype: String, Codable, Sendable, CaseIterable {
    case offensive, defensive, balanced, status, speed, counter

    var label: String {
        switch self {
        case .offensive: "Offensive"
        case .defensive: "Defensive"
        case .balanced: "Balanced"
        case .status: "Status"
        case .speed: "Speed"
        case .counter: "Type counter"
        }
    }

    /// One line describing their style.
    func blurb(gymType: String) -> String {
        switch self {
        case .offensive: "Hits first and hits hard."
        case .defensive: "Bulky Pokémon that wear you down."
        case .balanced: "A well-rounded team with no easy openings."
        case .status: "Poison, sleep, paralysis — patience is their weapon."
        case .speed: "Never lets you move first."
        case .counter: "Came with Pokémon that beat \(gymType.capitalized) types."
        }
    }
}

nonisolated struct FoeMon: Codable, Sendable, Equatable {
    var species: Int
    var level: Int
}

/// A challenger or a League member, as fought.
nonisolated struct LeagueFoe: Codable, Sendable, Equatable {
    var name: String
    /// "Ace Trainer", "Rival", "Elite Four", "Champion".
    var title: String
    var sprite: String
    var archetype: ChallengerArchetype
    var team: [FoeMon]
    /// Extra stat training (like EVs) — the higher, the tougher.
    var training: Double
    /// Difficulty, 1–5.
    var stars: Int
    /// A short description / what they say.
    var line: String
    var rivalID: String?
    /// The League member being challenged (promotion / title battles).
    var npcID: String?

    var level: Int { team.map(\.level).max() ?? 1 }
    var fullName: String { title.isEmpty ? name : "\(title) \(name)" }

    init(name: String, title: String, sprite: String, archetype: ChallengerArchetype, team: [FoeMon],
         training: Double, stars: Int, line: String, rivalID: String? = nil, npcID: String? = nil) {
        self.name = name; self.title = title; self.sprite = sprite; self.archetype = archetype
        self.team = team; self.training = training; self.stars = stars; self.line = line
        self.rivalID = rivalID; self.npcID = npcID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.value(.name, or: "Trainer")
        title = c.value(.title, or: "")
        sprite = c.value(.sprite, or: "acetrainer-gen4dp")
        archetype = c.value(.archetype, or: .balanced)
        team = c.value(.team, or: [])
        training = c.value(.training, or: 0)
        stars = c.value(.stars, or: 1)
        line = c.value(.line, or: "")
        rivalID = c.value(.rivalID, or: nil)
        npcID = c.value(.npcID, or: nil)
    }
}

nonisolated struct LeagueChallenge: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var kind: LeagueChallengeKind
    var foe: LeagueFoe
    var createdAt: Date
    /// When they give up waiting (no penalty). Nil = waits for you.
    var expiresAt: Date?

    init(kind: LeagueChallengeKind, foe: LeagueFoe, createdAt: Date, expiresAt: Date?) {
        self.kind = kind; self.foe = foe; self.createdAt = createdAt; self.expiresAt = expiresAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, or: UUID())
        kind = c.value(.kind, or: .tough)
        foe = try c.decode(LeagueFoe.self, forKey: .foe)
        createdAt = c.value(.createdAt, or: Date())
        expiresAt = c.value(.expiresAt, or: nil)
    }
}

/// One finished defense / battle, for the gym's recent history.
nonisolated struct LeagueResult: Codable, Sendable, Equatable {
    var date: Date
    var foeName: String
    var foeSprite: String
    var kind: LeagueChallengeKind
    var won: Bool
    var pdlDelta: Int
    var manual: Bool
    var summary: String
}

nonisolated struct LeagueNewsItem: Codable, Sendable, Equatable {
    var date: Date
    var text: String
    /// About you (also shown as a notch notification) vs. the world around you.
    var personal: Bool
}

/// Your gym's look, chosen when you found it.
nonisolated struct PlayerGym: Codable, Sendable, Equatable {
    var name: String
    var type: String
    var badgeName: String
    /// Official badge artwork used as your badge's shape (PokéAPI badge id).
    var badgeArt: Int
    /// Visual template (GymLook).
    var look: Int
    /// Your ace: leads every battle.
    var aceID: UUID?
    var foundedAt: Date
    /// The League member who handed you their gym (returns if you move up).
    var replacedLeaderID: String

    init(name: String, type: String, badgeName: String, badgeArt: Int, look: Int, aceID: UUID? = nil,
         foundedAt: Date, replacedLeaderID: String) {
        self.name = name; self.type = type; self.badgeName = badgeName; self.badgeArt = badgeArt
        self.look = look; self.aceID = aceID; self.foundedAt = foundedAt; self.replacedLeaderID = replacedLeaderID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.value(.name, or: "My Gym")
        type = c.value(.type, or: "normal")
        badgeName = c.value(.badgeName, or: "Badge")
        badgeArt = c.value(.badgeArt, or: 1)
        look = c.value(.look, or: 0)
        aceID = c.value(.aceID, or: nil)
        foundedAt = c.value(.foundedAt, or: Date())
        replacedLeaderID = c.value(.replacedLeaderID, or: "")
    }
}

nonisolated struct RegionLeagueState: Codable, Sendable, Equatable {
    var gym: PlayerGym?
    var rank: LeagueRank = .gymLeader
    var rankSince: Date?
    var pdl = LeagueBalance.startPDL
    var bestPDL = LeagueBalance.startPDL
    /// Registered defense team (exclusive to this region).
    var team: [UUID] = []
    var wins = 0
    var losses = 0
    var badgesGiven = 0
    var reputation = LeagueBalance.startReputation
    var streak = 0
    var bestStreak = 0
    var titleDefenses = 0
    var recent: [LeagueResult] = []
    var pending: [LeagueChallenge] = []
    var news: [LeagueNewsItem] = []
    /// Ranking drift of League members (from world news).
    var npcRating: [String: Int] = [:]
    /// The Elite Four member / Champion whose seat you hold right now.
    var displacedNPC: String?
    /// Last time a title challenger came (Champion only).
    var lastTitleChallengeAt: Date?
    /// One-time rewards already announced ("reign-7").
    var milestones: Set<String> = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        gym = c.value(.gym, or: nil)
        rank = c.value(.rank, or: .gymLeader)
        rankSince = c.value(.rankSince, or: nil)
        pdl = c.value(.pdl, or: LeagueBalance.startPDL)
        bestPDL = c.value(.bestPDL, or: LeagueBalance.startPDL)
        team = c.value(.team, or: [])
        wins = c.value(.wins, or: 0)
        losses = c.value(.losses, or: 0)
        badgesGiven = c.value(.badgesGiven, or: 0)
        reputation = c.value(.reputation, or: LeagueBalance.startReputation)
        streak = c.value(.streak, or: 0)
        bestStreak = c.value(.bestStreak, or: 0)
        titleDefenses = c.value(.titleDefenses, or: 0)
        recent = c.value(.recent, or: [])
        pending = c.value(.pending, or: [])
        news = c.value(.news, or: [])
        npcRating = c.value(.npcRating, or: [:])
        displacedNPC = c.value(.displacedNPC, or: nil)
        lastTitleChallengeAt = c.value(.lastTitleChallengeAt, or: nil)
        milestones = c.value(.milestones, or: [])
    }

    var isFounded: Bool { gym != nil }
    var gymLevel: Int { LeagueBalance.gymLevel(wins: wins) }
}

/// A trainer who keeps coming back.
nonisolated struct LeagueRival: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    var sprite: String
    var archetype: ChallengerArchetype
    var favoredType: String
    var meetings = 0
    var playerWins = 0
    var rivalWins = 0
    var lastMet: Date?
    /// World news said they're training to come back: they're next.
    var returning = false

    init(id: String, name: String, sprite: String, archetype: ChallengerArchetype, favoredType: String) {
        self.id = id; self.name = name; self.sprite = sprite; self.archetype = archetype; self.favoredType = favoredType
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, or: UUID().uuidString)
        name = c.value(.name, or: "Ren")
        sprite = c.value(.sprite, or: "acetrainer-gen4dp")
        archetype = c.value(.archetype, or: .balanced)
        favoredType = c.value(.favoredType, or: "normal")
        meetings = c.value(.meetings, or: 0)
        playerWins = c.value(.playerWins, or: 0)
        rivalWins = c.value(.rivalWins, or: 0)
        lastMet = c.value(.lastMet, or: nil)
        returning = c.value(.returning, or: false)
    }
}

nonisolated struct LegacyEntry: Codable, Sendable, Equatable {
    var date: Date
    var region: String
    var text: String
}

nonisolated struct LeagueNetworkState: Codable, Sendable, Equatable {
    var regions: [String: RegionLeagueState] = [:]
    var rivals: [LeagueRival] = []
    /// Timestamps that pace the on-demand world (no background work).
    var lastArrivalAt: Date?
    var lastNewsAt: Date?
    var legacy: [LegacyEntry] = []
    var gymsFounded = 0
    var titlesWon = 0
    var titlesReclaimed = 0
    var promotions = 0
    var bestPDL = 0
    var bestStreak = 0
    var longestReignDays = 0
    /// Regions whose title you held and lost (winning it back = "reclaimed").
    var lostTitles: Set<String> = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        regions = c.value(.regions, or: [:])
        rivals = c.value(.rivals, or: [])
        lastArrivalAt = c.value(.lastArrivalAt, or: nil)
        lastNewsAt = c.value(.lastNewsAt, or: nil)
        legacy = c.value(.legacy, or: [])
        gymsFounded = c.value(.gymsFounded, or: 0)
        titlesWon = c.value(.titlesWon, or: 0)
        titlesReclaimed = c.value(.titlesReclaimed, or: 0)
        promotions = c.value(.promotions, or: 0)
        bestPDL = c.value(.bestPDL, or: 0)
        bestStreak = c.value(.bestStreak, or: 0)
        longestReignDays = c.value(.longestReignDays, or: 0)
        lostTitles = c.value(.lostTitles, or: [])
    }

    func region(_ region: GymRegion) -> RegionLeagueState { regions[region.rawValue] ?? RegionLeagueState() }

    /// Which region's team holds a Pokémon (a Pokémon defends one region only).
    func regionHolding(_ id: UUID) -> String? {
        regions.first { $0.value.team.contains(id) }?.key
    }
}
