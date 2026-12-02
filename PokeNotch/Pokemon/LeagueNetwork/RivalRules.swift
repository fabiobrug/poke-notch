//
//  RivalRules.swift
//  PokeNotch
//
//  How close you and a rival are, what they say right now, and their visits.
//  Pure rules: the lines themselves are in RivalCast.swift.
//

import Foundation

/// How close you two are. Fights and talks bring you closer; nothing takes it away.
nonisolated enum RivalBond: Int, CaseIterable, Sendable, Comparable {
    case newcomer, rival, worthy, lifelong

    var title: String {
        switch self {
        case .newcomer: "Just met"
        case .rival: "Rival"
        case .worthy: "Worthy rival"
        case .lifelong: "Lifelong rival"
        }
    }

    /// Fights plus talks needed.
    var points: Int {
        switch self {
        case .newcomer: 0
        case .rival: 2
        case .worthy: 4
        case .lifelong: 7
        }
    }

    /// Which of their three sets of lines they use.
    var tone: Int {
        switch self {
        case .newcomer, .rival: 0
        case .worthy: 1
        case .lifelong: 2
        }
    }

    var next: RivalBond? { RivalBond(rawValue: rawValue + 1) }

    static func at(_ points: Int) -> RivalBond { allCases.last { points >= $0.points } ?? .newcomer }

    static func < (a: RivalBond, b: RivalBond) -> Bool { a.rawValue < b.rawValue }
}

/// A rival standing in your gym, with something to say.
nonisolated struct RivalVisit: Codable, Sendable, Equatable {
    var rivalID: String
    /// Which part of their story (nil = just dropping in).
    var scene: Int?
    /// Which short visit, when there's no story to tell.
    var dropIn: Int
    var expiresAt: Date

    init(rivalID: String, scene: Int?, dropIn: Int, expiresAt: Date) {
        self.rivalID = rivalID; self.scene = scene; self.dropIn = dropIn; self.expiresAt = expiresAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rivalID = c.value(.rivalID, or: "")
        scene = c.value(.scene, or: nil)
        dropIn = c.value(.dropIn, or: 0)
        expiresAt = c.value(.expiresAt, or: .distantPast)
    }
}

nonisolated enum RivalRules {
    /// Between one visit and the next.
    static let visitInterval: TimeInterval = 18 * 60 * 60
    /// How long they wait for you.
    static let visitStay: TimeInterval = 24 * 60 * 60
    /// Fights plus talks before each part of their story.
    static let scenePoints = [1, 4, 7]
    /// What they bring with each part.
    static let sceneCandy = [8, 16, 30]
    static let longTime: TimeInterval = 7 * 24 * 60 * 60

    static func nextScene(_ rival: LeagueRival) -> Int? {
        guard rival.scenes < scenePoints.count, rival.points >= scenePoints[rival.scenes] else { return nil }
        return rival.scenes
    }

    /// Who comes by next: someone with a story to tell first, then a friend dropping in.
    static func visit(rivals: [LeagueRival], busy: Set<String>, seed: UInt64, now: Date) -> RivalVisit? {
        var rng = SeededGenerator(seed: seed)
        let met = rivals.filter { $0.meetings > 0 && !busy.contains($0.id) && RivalCast.character($0.id) != nil }
        let telling = met.filter { nextScene($0) != nil }
        let pool = telling.isEmpty ? met.filter { $0.bond >= .rival } : telling
        guard !pool.isEmpty else { return nil }
        let rival = pool[Int(rng.next() % UInt64(pool.count))]
        return RivalVisit(rivalID: rival.id, scene: nextScene(rival), dropIn: Int(rng.next() % 2),
                          expiresAt: now.addingTimeInterval(visitStay))
    }

    /// Their six, as many as they bring today: their partner always comes, and goes last.
    static func team(_ c: RivalCharacter, size: Int, lastSpeciesID: Int) -> [Int] {
        let known = c.team.filter { $0 <= lastSpeciesID }
        guard let partner = known.first else { return [] }
        return Array(known.dropFirst().prefix(max(0, size - 1))) + [partner]
    }

    /// Chance a rival wins a fight of their own, from their record.
    static func winChance(_ rival: LeagueRival) -> Double {
        min(0.95, max(0.4, Double(rival.careerWins + 2) / Double(rival.careerWins + rival.careerLosses + 3)))
    }

    /// Where their own record puts them among Gym Leaders (world ranking).
    static func rating(_ rival: LeagueRival) -> Int {
        let fights = max(1, rival.careerWins + rival.careerLosses)
        return 300 + 500 * rival.careerWins / fights + min(100, rival.careerWins / 2)
    }
}

/// What your career looks like to them, and the names their lines use.
nonisolated struct RivalContext: Sendable {
    var you: String
    var gym: String
    var region: String
    var type: String
    var record: String
    var lead: String
    /// What's true in your career right now.
    var moments: Set<RivalMoment> = []
    var now: Date
}

nonisolated enum RivalVoice {
    static func fill(_ text: String, _ ctx: RivalContext, _ rival: LeagueRival) -> String {
        guard text.contains("{") else { return text }
        var out = text
        for (key, value) in ["you": ctx.you, "gym": ctx.gym, "region": ctx.region, "type": ctx.type, "record": ctx.record,
                             "lead": ctx.lead, "mvp": rival.lastMVP ?? ctx.lead,
                             "theirs": "\(rival.careerWins)–\(rival.careerLosses)"] {
            out = out.replacingOccurrences(of: "{\(key)}", with: value)
        }
        return out
    }

    /// What they say before the battle, and the moment of your career they just brought up.
    static func intro(_ rival: LeagueRival, _ ctx: RivalContext) -> (pages: [String], moment: RivalMoment?) {
        guard let c = RivalCast.character(rival.id) else { return (["\(rival.name) is here to battle you."], nil) }
        func say(_ lines: [String]) -> [String] { lines.map { fill($0, ctx, rival) } }
        if rival.meetings == 0 { return (say(c.first), nil) }
        for moment in RivalMoment.allCases
        where ctx.moments.contains(moment) && !rival.heard.contains(moment.rawValue) {
            if let line = c.moments[moment] { return (say([line]), moment) }
        }
        if let last = rival.lastMet, ctx.now.timeIntervalSince(last) > RivalRules.longTime { return (say([c.longTime]), nil) }
        // A Pokémon of yours that beat most of their team gets remembered.
        if rival.lastWon == true, let mvp = rival.lastMVP, rival.meetings % 2 == 0 {
            return (say(["I still remember what your \(mvp) did to my team.", c.afterYouWon[rival.bond.tone]]), nil)
        }
        let youWon = rival.lastWon ?? (rival.playerWins >= rival.rivalWins)
        return (say([(youWon ? c.afterYouWon : c.afterTheyWon)[rival.bond.tone]]), nil)
    }

    /// What they say when the battle ends.
    static func closing(_ rival: LeagueRival, playerWon: Bool, _ ctx: RivalContext) -> String? {
        RivalCast.character(rival.id).map { fill((playerWon ? $0.losing : $0.winning)[rival.bond.tone], ctx, rival) }
    }

    static func visit(_ visit: RivalVisit, _ rival: LeagueRival, _ ctx: RivalContext) -> [String] {
        guard let c = RivalCast.character(rival.id) else { return [] }
        let lines = visit.scene.flatMap { c.visits.indices.contains($0) ? c.visits[$0] : nil }
            ?? [c.dropIns[min(max(0, visit.dropIn), c.dropIns.count - 1)]]
        return lines.map { fill($0, ctx, rival) }
    }
}
