//
//  WorldsRules.swift
//  PokeNotch
//
//  The World Championship: once a month, the best sixteen trainers of the world
//  ranking in a knockout bracket. You play only if you're one of them. Pure rules;
//  what happens in the game is in GameStore+Worlds.swift. Everything happens on this
//  Mac: the other fifteen are the League's own trainers.
//

import Foundation

// MARK: - Who plays

nonisolated struct WorldsEntrant: Codable, Sendable, Equatable, Identifiable {
    /// A League member's id, a rival's id, or "you".
    var id: String
    var name: String
    var sprite: String
    var region: String
    var rank: LeagueRank
    /// "Johto Champion", or a rival's own record.
    var title: String
    var score: Int
    /// Their place in the world ranking when the bracket was drawn.
    var position: Int
    var isRival = false

    static let you = "you"
    var isYou: Bool { id == Self.you }

    init(_ row: WorldRanking.Row) {
        id = row.id; name = row.name; sprite = row.sprite; region = row.region.rawValue; rank = row.rank
        title = row.title; score = row.score; position = row.position; isRival = row.isRival
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = c.value(.name, or: "Trainer")
        sprite = c.value(.sprite, or: "acetrainer-gen4dp")
        region = c.value(.region, or: GymRegion.kanto.rawValue)
        rank = c.value(.rank, or: .gymLeader)
        title = c.value(.title, or: "")
        score = c.value(.score, or: 0)
        position = c.value(.position, or: 0)
        isRival = c.value(.isRival, or: false)
    }
}

// MARK: - The rounds

nonisolated enum WorldsRound: Int, CaseIterable, Sendable, Comparable {
    case sixteen, quarter, semi, final

    var name: String {
        switch self {
        case .sixteen: "Round of 16"
        case .quarter: "Quarterfinals"
        case .semi: "Semifinals"
        case .final: "Final"
        }
    }

    /// "your quarterfinal".
    var match: String {
        switch self {
        case .sixteen: "round of 16 battle"
        case .quarter: "quarterfinal"
        case .semi: "semifinal"
        case .final: "final"
        }
    }

    var matches: Int { 8 >> rawValue }
    var next: WorldsRound? { WorldsRound(rawValue: rawValue + 1) }

    static func < (a: WorldsRound, b: WorldsRound) -> Bool { a.rawValue < b.rawValue }
}

nonisolated struct WorldsMatch: Sendable, Equatable {
    let round: WorldsRound
    /// Which one of the round, top to bottom.
    let slot: Int
    let a: WorldsEntrant
    let b: WorldsEntrant
    let winner: String?

    var hasYou: Bool { a.isYou || b.isYou }
    /// Who you'd face (nil when you aren't in it).
    var foe: WorldsEntrant? { a.isYou ? b : (b.isYou ? a : nil) }
}

// MARK: - One month's championship

nonisolated struct WorldsEdition: Codable, Sendable, Equatable, Identifiable {
    /// "2026-12".
    var id: String
    var seed: Int
    /// The sixteen, best first.
    var entrants: [WorldsEntrant]
    /// Who won each match, round by round ("" = not yet).
    var winners: [[String]]
    /// The last round of yours you were told about (−1 = none).
    var announced = -1

    init(id: String, seed: Int, entrants: [WorldsEntrant]) {
        self.id = id; self.seed = seed; self.entrants = entrants
        winners = WorldsRound.allCases.map { Array(repeating: "", count: $0.matches) }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        seed = c.value(.seed, or: 1)
        entrants = try c.decode([WorldsEntrant].self, forKey: .entrants)
        let saved: [[String]] = c.value(.winners, or: [])
        let known = Set(entrants.map(\.id))
        winners = WorldsRound.allCases.map { round in
            (0..<round.matches).map { i in
                guard saved.indices.contains(round.rawValue), saved[round.rawValue].indices.contains(i) else { return "" }
                return known.contains(saved[round.rawValue][i]) ? saved[round.rawValue][i] : ""
            }
        }
        announced = c.value(.announced, or: -1)
        guard entrants.count == WorldsRules.size, known.count == WorldsRules.size else {
            throw DecodingError.dataCorruptedError(forKey: .entrants, in: c, debugDescription: "not sixteen trainers")
        }
    }

    func entrant(_ id: String?) -> WorldsEntrant? { entrants.first { $0.id == id } }
    /// 1 (best) to 16.
    func seedNumber(_ id: String) -> Int { (entrants.firstIndex { $0.id == id } ?? 0) + 1 }
    var youPlay: Bool { entrants.contains(where: \.isYou) }

    /// Everyone still in, in bracket order (nil = waiting for the round before).
    func players(_ round: WorldsRound) -> [WorldsEntrant?] {
        guard let before = WorldsRound(rawValue: round.rawValue - 1) else {
            return WorldsRules.bracketOrder.map { entrants[$0 - 1] }
        }
        return winners[before.rawValue].map { entrant($0) }
    }

    /// The round's matches whose two trainers are known.
    func matches(_ round: WorldsRound) -> [WorldsMatch] {
        let players = players(round)
        return (0..<round.matches).compactMap { i in
            guard let a = players[i * 2], let b = players[i * 2 + 1] else { return nil }
            let won = winners[round.rawValue][i]
            return WorldsMatch(round: round, slot: i, a: a, b: b, winner: won.isEmpty ? nil : won)
        }
    }

    /// The first round with someone still to play (nil = it's over).
    var round: WorldsRound? { WorldsRound.allCases.first { winners[$0.rawValue].contains("") } }
    var champion: WorldsEntrant? { entrant(winners[WorldsRound.final.rawValue].first) }
    var isOver: Bool { champion != nil }

    /// Your battle of this round, still to be fought.
    var yourMatch: WorldsMatch? { round.flatMap { matches($0).first { $0.hasYou && $0.winner == nil } } }
    /// The battle you lost.
    var yourLoss: WorldsMatch? {
        WorldsRound.allCases.lazy.flatMap { matches($0) }.first { $0.hasYou && $0.winner != nil && $0.winner != WorldsEntrant.you }
    }
    /// You're in and nobody beat you.
    var youAreIn: Bool { youPlay && yourLoss == nil }

    mutating func decide(_ match: WorldsMatch, winner: String) {
        guard winners[match.round.rawValue][match.slot].isEmpty, winner == match.a.id || winner == match.b.id else { return }
        winners[match.round.rawValue][match.slot] = winner
    }
}

/// Who won a past one.
nonisolated struct WorldsChampion: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    var sprite: String
    var title: String
    var isYou: Bool

    init(id: String, name: String, sprite: String, title: String, isYou: Bool) {
        self.id = id; self.name = name; self.sprite = sprite; self.title = title; self.isYou = isYou
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = c.value(.name, or: "Trainer")
        sprite = c.value(.sprite, or: "acetrainer-gen4dp")
        title = c.value(.title, or: "")
        isYou = c.value(.isYou, or: false)
    }
}

nonisolated struct WorldsState: Codable, Sendable, Equatable {
    /// This month's, or the last one played.
    var current: WorldsEdition?
    /// Newest first.
    var champions: [WorldsChampion] = []
    /// Your trophy stays out of your gym (only its looks).
    var trophyHidden = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        current = c.value(.current, or: nil)
        champions = c.value(.champions, or: [])
        trophyHidden = c.value(.trophyHidden, or: false)
    }
}

// MARK: - Rules

nonisolated enum WorldsRules {
    static let size = 16
    /// The best rivals who get in without the ranking.
    static let wildCards = 2
    static let maxChampions = 12

    /// Standard bracket: the best two can only meet in the final.
    static let bracketOrder = [1, 16, 8, 9, 5, 12, 4, 13, 3, 14, 6, 11, 7, 10, 2, 15]

    // MARK: Days

    /// The first day of the month it's played on, and how long a round is open.
    static let firstDay = 21
    static let roundDays = 2
    static let lastDay = firstDay + roundDays * 4 - 1

    static func editionID(_ now: Date, calendar: Calendar = .current) -> String {
        String(DayKey.string(for: now, calendar: calendar).prefix(7))
    }

    static func isOn(_ now: Date, calendar: Calendar = .current) -> Bool {
        (firstDay...lastDay).contains(calendar.component(.day, from: now))
    }

    private static func date(_ id: String, day: Int, calendar: Calendar) -> Date {
        let parts = id.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return .distantFuture }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: day)) ?? .distantFuture
    }

    static func opens(_ id: String, _ round: WorldsRound, calendar: Calendar = .current) -> Date {
        date(id, day: firstDay + round.rawValue * roundDays, calendar: calendar)
    }

    /// The other results come in on the round's second day.
    static func results(_ id: String, _ round: WorldsRound, calendar: Calendar = .current) -> Date {
        date(id, day: firstDay + round.rawValue * roundDays + 1, calendar: calendar)
    }

    /// Past this, a battle you didn't fight is fought without you.
    static func closes(_ id: String, _ round: WorldsRound, calendar: Calendar = .current) -> Date {
        date(id, day: firstDay + (round.rawValue + 1) * roundDays, calendar: calendar)
    }

    /// When the next one starts.
    static func nextStart(after now: Date, calendar: Calendar = .current) -> Date {
        let this = opens(editionID(now, calendar: calendar), .sixteen, calendar: calendar)
        if now < this { return this }
        let next = calendar.date(byAdding: .month, value: 1, to: this) ?? this
        return opens(editionID(next, calendar: calendar), .sixteen, calendar: calendar)
    }

    /// "December 2026".
    static func name(_ id: String, calendar: Calendar = .current) -> String {
        date(id, day: 1, calendar: calendar).formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "en_US")))
    }

    /// "December 21".
    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "en_US")))
    }

    /// "in 3 days", "tomorrow", "today".
    static func wait(until date: Date, now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        return days <= 0 ? "today" : (days == 1 ? "tomorrow" : "in \(days) days")
    }

    // MARK: The field

    /// The top sixteen of the ranking, best first. Someone with a seat in two regions
    /// plays once, and the next in line takes the other place (never you: you have to
    /// be in the top sixteen yourself). Your best rivals can't climb that high by rank,
    /// so up to two of them take the last places, never yours.
    static func field(_ rows: [WorldRanking.Row], rivals: [LeagueRival]) -> [WorldsEntrant] {
        var names = Set<String>()
        var top: [WorldsEntrant] = []
        for row in rows where top.count < size {
            if row.isPlayer ? !qualifies(row.position) : (row.isRival || !names.insert(row.name).inserted) { continue }
            top.append(WorldsEntrant(row))
        }
        guard top.count == size else { return [] }
        let guests = rivals
            .filter { r in r.bond >= .rival && rows.contains { $0.id == r.id } }
            .sorted { $0.points != $1.points ? $0.points > $1.points : RivalRules.rating($0) > RivalRules.rating($1) }
            .prefix(wildCards)
        for rival in guests {
            guard let out = top.lastIndex(where: { !$0.isYou && !$0.isRival }),
                  let row = rows.first(where: { $0.id == rival.id }) else { break }
            top.remove(at: out)
            top.append(WorldsEntrant(row))
        }
        // Rivals are seeded after everyone who earned a place by rank.
        return top.filter { !$0.isRival } + top.filter(\.isRival)
    }

    /// You're one of the sixteen.
    static func qualifies(_ position: Int?) -> Bool { position.map { $0 <= size } ?? false }

    // MARK: Battles you don't see

    /// How good someone is in a battle between two others.
    private static func strength(_ e: WorldsEntrant) -> Double {
        e.isRival ? Double(LeagueRank.eliteFour.order * 2_000 + e.score % 2_000) : Double(e.score)
    }

    static func chance(_ a: WorldsEntrant, over b: WorldsEntrant) -> Double {
        1 / (1 + pow(10, (strength(b) - strength(a)) / 3_000))
    }

    /// The same battle always has the same result.
    static func winner(_ match: WorldsMatch, seed: Int) -> String {
        var rng = SeededGenerator(seed: UInt64(bitPattern: Int64(seed)) &+ UInt64(match.round.rawValue * 100 + match.slot) &* 0x9E37_79B9)
        let roll = Double(rng.next() % 10_000) / 10_000
        return roll < chance(match.a, over: match.b) ? match.a.id : match.b.id
    }

    // MARK: Who you face

    /// Always a little above your team, and harder every round.
    static func level(_ e: WorldsEntrant, round: WorldsRound, teamLevel: Int) -> Int {
        let edge: Int = e.isRival ? 3 : (e.rank == .champion ? 4 : 2)
        return min(100, max(5, teamLevel + edge + round.rawValue))
    }

    static func foe(_ e: WorldsEntrant, rival: LeagueRival?, round: WorldsRound, teamLevel: Int, lastSpeciesID: Int) -> LeagueFoe? {
        if e.isRival {
            guard let rival, let c = RivalCast.character(rival.id) else { return nil }
            let level = Self.level(e, round: round, teamLevel: teamLevel)
            let team = RivalRules.team(c, size: LeagueBalance.teamSize, lastSpeciesID: lastSpeciesID)
            guard !team.isEmpty else { return nil }
            return LeagueFoe(name: rival.name, title: "Rival", sprite: rival.look, archetype: rival.archetype,
                             team: team.map { FoeMon(species: $0, level: level) }, training: 0.15, stars: 5,
                             line: "\(rival.name) made it to the World Championship too.", rivalID: rival.id)
        }
        guard let region = GymRegion(rawValue: e.region), let npc = LeagueHierarchy.npc(e.id, in: region) else { return nil }
        let level = Self.level(e, round: round, teamLevel: teamLevel)
        return LeagueFoe(name: npc.name, title: npc.rank.title, sprite: npc.sprite, archetype: .balanced,
                         team: npc.roster.map { FoeMon(species: $0, level: level) },
                         training: LeagueBalance.npcTraining(npc.rank), stars: 5,
                         line: "\(npc.name) came from \(region.name) to win it all.", npcID: npc.id)
    }

    // MARK: What it pays

    static func prize(_ round: WorldsRound, won: Bool) -> Int {
        guard won else { return 300 }
        return switch round {
        case .sixteen: 800
        case .quarter: 1_200
        case .semi: 2_000
        case .final: 6_000
        }
    }

    static let titleCandy = 30
}
