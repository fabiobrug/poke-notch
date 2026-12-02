//
//  LeagueNetworkModel.swift
//  PokeNotch
//
//  Saved state of the Pokémon League Network (the post-League endgame): one career
//  at a time — your gym, rank, PDL, defense team, record and pending challengers in
//  the active region — plus every region's news, your rivals and your legacy. A handful of small records in extras.json — no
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

    static func < (a: LeagueRank, b: LeagueRank) -> Bool { a.order < b.order }
}

nonisolated enum LeagueChallengeKind: String, Codable, Sendable {
    /// Resolved automatically by your gym (no battle screen).
    case regular
    /// A strong challenger, a returning rival or a title challenger: fought by hand.
    case tough, rival, title
    /// Rank changes: a real battle against the seat's holder / to keep your seat.
    case promotion, permanence
    /// The World Championship, and its final.
    case worlds, worldsFinal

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
        case .worlds: "World Championship"
        case .worldsFinal: "World final"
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

/// Your gym (and you as its Leader): chosen when you found it, edited any time.
nonisolated struct PlayerGym: Codable, Sendable, Equatable {
    var name: String
    var type: String
    var badgeName: String
    /// Official badge artwork used as your badge's shape (PokéAPI badge id).
    var badgeArt: Int
    /// Badge color (BadgeTint; 0 = the artwork's own colors).
    var badgeTint = 0
    /// Your rooms, one per rank: the gym (GymLook), the Elite Four room (EliteRoomLook)
    /// and the Champion's room (ChampionRoomLook).
    var look: Int
    var eliteLook = 0
    var championLook = 0
    /// Your epithet: "the Ice Queen". Empty = none.
    var title = ""
    /// What you say before a battle, after winning and after losing. Empty = the default line.
    var introLine = ""
    var winLine = ""
    var loseLine = ""
    /// Your ace: leads every battle.
    /// Legacy: the old League team's lead. Your party is the team now (its order is
    /// battle order); kept only so older saves round-trip.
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
        badgeTint = c.value(.badgeTint, or: 0)
        look = c.value(.look, or: 0)
        eliteLook = c.value(.eliteLook, or: 0)
        championLook = c.value(.championLook, or: 0)
        title = c.value(.title, or: "")
        introLine = c.value(.introLine, or: "")
        winLine = c.value(.winLine, or: "")
        loseLine = c.value(.loseLine, or: "")
        aceID = c.value(.aceID, or: nil)
        foundedAt = c.value(.foundedAt, or: Date())
        replacedLeaderID = c.value(.replacedLeaderID, or: "")
    }

    /// The room you battle in at `rank`.
    func room(for rank: LeagueRank) -> Int {
        switch rank {
        case .gymLeader: look
        case .eliteFour: eliteLook
        case .champion: championLook
        }
    }

    /// The line you say, falling back to a default for your type.
    var intro: String { introLine.isEmpty ? GymPresets.introLine(type: type) : introLine }
    var onWin: String { winLine.isEmpty ? GymPresets.winLine(type: type) : winLine }
    var onLose: String { loseLine.isEmpty ? GymPresets.loseLine(type: type) : loseLine }
}

nonisolated struct RegionLeagueState: Codable, Sendable, Equatable {
    var gym: PlayerGym?
    var rank: LeagueRank = .gymLeader
    var rankSince: Date?
    var pdl = LeagueBalance.startPDL
    var bestPDL = LeagueBalance.startPDL
    /// Legacy: the old separate defense team. Your party defends your gym now; kept
    /// only so older saves round-trip.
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
    /// What you've built in this gym, and its prize money.
    var build = GymBuild()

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
        build = c.value(.build, or: GymBuild())
    }

    var isFounded: Bool { gym != nil }
    var gymLevel: Int { build.gymLevel }

    /// What's left of a region after you leave it: the world (news, the members'
    /// ranking drift) carries on; your seat, record and everything you built don't.
    func retired() -> RegionLeagueState {
        var r = RegionLeagueState()
        r.news = news
        r.npcRating = npcRating
        return r
    }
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
    /// Who won the last time (true = you).
    var lastWon: Bool?
    /// Your Pokémon that beat most of their team last time.
    var lastMVP: String?
    /// Moments of your career they already talked about (RivalMoment).
    var heard: Set<String> = []
    /// Parts of their story you've heard.
    var scenes = 0
    /// Their own record, everywhere.
    var careerWins = 0
    var careerLosses = 0
    /// The Pokémon of theirs you've faced.
    var seenTeam: [Int] = []

    /// Fights plus talks: what brings you two closer.
    var points: Int { meetings + scenes }
    var bond: RivalBond { RivalBond.at(points) }
    var epithet: String? { RivalCast.character(id)?.epithet }
    /// How they look now (some grow up along the way).
    var look: String {
        guard let c = RivalCast.character(id) else { return sprite }
        return bond >= .worthy ? (c.grownSprite ?? c.sprite) : c.sprite
    }

    init(_ c: RivalCharacter) {
        id = c.id; name = c.name; sprite = c.sprite; archetype = c.archetype; favoredType = c.type
        careerWins = c.start.wins; careerLosses = c.start.losses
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
        lastWon = c.value(.lastWon, or: nil)
        lastMVP = c.value(.lastMVP, or: nil)
        heard = c.value(.heard, or: [])
        scenes = c.value(.scenes, or: 0)
        let start = RivalCast.character(id)?.start
        careerWins = c.value(.careerWins, or: start?.wins ?? 0)
        careerLosses = c.value(.careerLosses, or: start?.losses ?? 0)
        seenTeam = c.value(.seenTeam, or: [])
    }
}

nonisolated struct LegacyEntry: Codable, Sendable, Equatable {
    var date: Date
    var region: String
    var text: String
}

nonisolated struct LeagueNetworkState: Codable, Sendable, Equatable {
    var regions: [String: RegionLeagueState] = [:]
    /// The one region where your League career runs (nil = not founded yet).
    var activeRegion: String?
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
    /// Your record as a fighter, across every region (the fights are in FightLog).
    var career = CareerRecord()
    /// A rival standing in your gym right now.
    var visit: RivalVisit?
    var lastVisitAt: Date?
    /// The gyms you left, newest first.
    var pastGyms: [PastGym] = []
    /// The most stars each region's gym had when you left it: yours for good.
    var heritage: [String: Int] = [:]
    /// Regions where you raised the golden statue.
    var statues: Set<String> = []
    /// Friends whose codes you pasted.
    var friends = FriendsState()
    /// The monthly World Championship.
    var worlds = WorldsState()

    /// Every star you've brought with you.
    var heritageStars: Int { heritage.values.reduce(0) { $0 + min(5, max(0, $1)) } }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        regions = c.value(.regions, or: [:])
        activeRegion = c.value(.activeRegion, or: nil)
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
        career = c.value(.career, or: CareerRecord())
        visit = c.value(.visit, or: nil)
        lastVisitAt = c.value(.lastVisitAt, or: nil)
        pastGyms = c.value(.pastGyms, or: [])
        heritage = c.value(.heritage, or: [:])
        statues = c.value(.statues, or: [])
        friends = c.value(.friends, or: FriendsState())
        worlds = c.value(.worlds, or: WorldsState())
    }

    func region(_ region: GymRegion) -> RegionLeagueState { regions[region.rawValue] ?? RegionLeagueState() }
}
