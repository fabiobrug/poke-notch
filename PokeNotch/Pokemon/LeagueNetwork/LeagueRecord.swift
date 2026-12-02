//
//  LeagueRecord.swift
//  PokeNotch
//
//  Your career as a fighter: every League fight kept forever, the totals behind
//  your record, and fame (earned only by results, and by rank past Star).
//
//  Kept light on purpose: fights are one line each in their own file, appended
//  when a fight ends and read only while the Record screen is open. The save
//  itself (rewritten on every change) holds just the totals, which never grow.
//

import Foundation
import os

// MARK: - One fight

nonisolated struct LeagueFight: Codable, Sendable, Equatable, Identifiable {
    var date: Date
    var region: String
    var foe: String
    var sprite: String
    var kind: LeagueChallengeKind
    var won: Bool
    var manual: Bool
    var pdl: Int
    /// Your rank when you fought.
    var rank: LeagueRank
    /// Unknown (nil) for fights from before the record was kept.
    var foeLevel: Int?
    var teamLevel: Int?
    var stars: Int?
    /// Pokémon left standing on your side, out of how many (hand-fought).
    var left: Int?
    var team: Int?
    /// Who took the most knockouts, and how many (hand-fought).
    var mvp: String?
    var knockouts: Int?
    /// Your chance of winning, as a percentage (defended by your gym).
    var chance: Int?
    /// What decided it (defended by your gym).
    var reason: String?
    var rivalID: String?

    var id: String { "\(date.timeIntervalSince1970)-\(foe)" }

    /// You won a fight you were expected to lose.
    var isUpset: Bool { won && (chance.map { $0 < 40 } ?? ((foeLevel ?? 0) >= (teamLevel ?? 100) + 8)) }

    /// You lost a fight you were expected to win.
    var isShock: Bool { !won && (chance ?? 0) >= 75 }

    /// "Lv 62 · ★★★★ · 3/6 left · Metagross 3 KOs"
    var detail: String {
        var parts: [String] = []
        if let foeLevel { parts.append("Lv \(foeLevel)") }
        if let stars { parts.append(String(repeating: "★", count: max(1, min(5, stars)))) }
        if let left, let team { parts.append(won ? "\(left)/\(team) left" : (left > 0 ? "you ran" : "wiped out")) }
        if let mvp, let knockouts, knockouts > 0 { parts.append("\(mvp) \(knockouts) KO\(knockouts == 1 ? "" : "s")") }
        if let reason { parts.append(isShock ? "a shock loss" : reason) }
        return parts.isEmpty ? (manual ? "hand-fought" : "gym defense") : parts.joined(separator: " · ")
    }

    // Short keys: there are thousands of these in a year.
    enum CodingKeys: String, CodingKey {
        case date = "d", region = "r", foe = "n", sprite = "s", kind = "k", won = "w", manual = "m", pdl = "p"
        case rank = "rk", foeLevel = "fl", teamLevel = "tl", stars = "st", left = "l", team = "t", mvp = "v"
        case knockouts = "ko", chance = "c", reason = "y", rivalID = "rv"
    }

    init(date: Date, region: String, foe: String, sprite: String, kind: LeagueChallengeKind, won: Bool, manual: Bool,
         pdl: Int, rank: LeagueRank) {
        self.date = date; self.region = region; self.foe = foe; self.sprite = sprite; self.kind = kind
        self.won = won; self.manual = manual; self.pdl = pdl; self.rank = rank
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decode(Date.self, forKey: .date)
        won = try c.decode(Bool.self, forKey: .won)
        region = c.value(.region, or: "")
        foe = c.value(.foe, or: "Trainer")
        sprite = c.value(.sprite, or: "acetrainer-gen4dp")
        kind = c.value(.kind, or: .regular)
        manual = c.value(.manual, or: false)
        pdl = c.value(.pdl, or: 0)
        rank = c.value(.rank, or: .gymLeader)
        foeLevel = c.value(.foeLevel, or: nil)
        teamLevel = c.value(.teamLevel, or: nil)
        stars = c.value(.stars, or: nil)
        left = c.value(.left, or: nil)
        team = c.value(.team, or: nil)
        mvp = c.value(.mvp, or: nil)
        knockouts = c.value(.knockouts, or: nil)
        chance = c.value(.chance, or: nil)
        reason = c.value(.reason, or: nil)
        rivalID = c.value(.rivalID, or: nil)
    }
}

/// How a fight went, known only right when it ends.
nonisolated struct FightDetail: Sendable, Equatable {
    var left: Int?
    var team: Int?
    var mvp: String?
    var knockouts: Int?
    var chance: Int?
    var reason: String?
}

// MARK: - The file

/// One JSON line per fight, oldest first. Appending never rewrites what's there,
/// and an unreadable line is skipped instead of losing the rest.
nonisolated struct FightLog: Sendable {
    let url: URL
    /// Unit tests run inside the app: the user's own file is never written there.
    var readOnly = false

    func append(_ fights: [LeagueFight]) {
        guard !readOnly, !fights.isEmpty else { return }
        var data = Data()
        for fight in fights {
            guard let line = try? JSONEncoder().encode(fight) else { continue }
            data.append(line)
            data.append(0x0A)
        }
        AppPaths.ensureDirectory(url.deletingLastPathComponent())
        do {
            guard FileManager.default.fileExists(atPath: url.path) else {
                return try data.write(to: url, options: .atomic)
            }
            let handle = try FileHandle(forUpdating: url)
            defer { try? handle.close() }
            let end = try handle.seekToEnd()
            if end > 0 {
                // A line cut short (the Mac lost power) must not swallow this one.
                try handle.seek(toOffset: end - 1)
                if try handle.read(upToCount: 1) != Data([0x0A]) { data.insert(0x0A, at: 0) }
            }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            Log.pokemon.error("fight log: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The newest `limit` fights, newest first. Only those lines are decoded.
    func newest(_ limit: Int) -> [LeagueFight] {
        guard limit > 0, let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return [] }
        let decoder = JSONDecoder()
        var out: [LeagueFight] = []
        var end = data.endIndex
        while end > data.startIndex, out.count < limit {
            let start = data[..<end].lastIndex(of: 0x0A).map { $0 + 1 } ?? data.startIndex
            if start < end, let fight = try? decoder.decode(LeagueFight.self, from: data[start..<end]) { out.append(fight) }
            end = max(data.startIndex, start - 1)
            if start == data.startIndex { break }
        }
        return out
    }

    /// Every fight, oldest first (save export).
    func all() -> [LeagueFight] { newest(.max).reversed() }

    func replace(with fights: [LeagueFight]) {
        remove()
        append(fights)
    }

    func remove() {
        guard !readOnly else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Totals

nonisolated struct CareerRecord: Codable, Sendable, Equatable {
    struct BestWin: Codable, Sendable, Equatable {
        var foe: String
        var sprite: String
        var level: Int?
        var date: Date
        var score: Int
    }

    var wins = 0
    var losses = 0
    var streak = 0
    var bestStreak = 0
    var upsets = 0
    var handWins = 0
    var handLosses = 0
    var defenses = 0
    var fame = 0
    /// The highest tier already announced.
    var bestTier = 0
    var highestRank: LeagueRank = .gymLeader
    /// Titles won, per region (they're yours for good).
    var belts: [String: Int] = [:]
    /// World Championships won.
    var worldTitles = 0
    var bestWin: BestWin?
    /// Fights from before the record was kept are in.
    var imported = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        wins = c.value(.wins, or: 0)
        losses = c.value(.losses, or: 0)
        streak = c.value(.streak, or: 0)
        bestStreak = c.value(.bestStreak, or: 0)
        upsets = c.value(.upsets, or: 0)
        handWins = c.value(.handWins, or: 0)
        handLosses = c.value(.handLosses, or: 0)
        defenses = c.value(.defenses, or: 0)
        fame = c.value(.fame, or: 0)
        bestTier = c.value(.bestTier, or: 0)
        highestRank = c.value(.highestRank, or: .gymLeader)
        belts = c.value(.belts, or: [:])
        worldTitles = c.value(.worldTitles, or: 0)
        bestWin = c.value(.bestWin, or: nil)
        imported = c.value(.imported, or: false)
    }

    var tier: FameTier { FameTier.at(fame: fame, highestRank: highestRank, belts: belts.count) }

    mutating func add(_ fight: LeagueFight) {
        if fight.won {
            wins += 1
            streak += 1
            bestStreak = max(bestStreak, streak)
            if fight.manual { handWins += 1 }
            if fight.isUpset { upsets += 1 }
            if fight.rank == .champion, fight.kind == .title || fight.kind == .permanence { defenses += 1 }
            if fight.kind == .promotion, let next = fight.rank.next {
                highestRank = max(highestRank, next)
                if next == .champion { belts[fight.region, default: 0] += 1 }
            }
            if fight.kind == .worldsFinal { worldTitles += 1 }
            let score = Fame.bigness(fight)
            if score >= bestWin?.score ?? 0 {
                bestWin = BestWin(foe: fight.foe, sprite: fight.sprite, level: fight.foeLevel, date: fight.date, score: score)
            }
        } else {
            losses += 1
            streak = 0
            if fight.manual { handLosses += 1 }
        }
        highestRank = max(highestRank, fight.rank)
        fame = max(0, fame + Fame.points(fight))
    }
}

// MARK: - Fame

nonisolated enum FameTier: Int, CaseIterable, Sendable, Comparable {
    case rookie, prospect, sensation, star, worldStar, legend

    var title: String {
        switch self {
        case .rookie: "Rookie"
        case .prospect: "Prospect"
        case .sensation: "Sensation"
        case .star: "Star"
        case .worldStar: "World Star"
        case .legend: "Legend"
        }
    }

    var fame: Int {
        switch self {
        case .rookie: 0
        case .prospect: 40
        case .sensation: 150
        case .star: 400
        case .worldStar: 900
        case .legend: 2_000
        }
    }

    /// Past Sensation, fame alone isn't enough: your rank has to back it up.
    func earned(highestRank: LeagueRank, belts: Int) -> Bool {
        switch self {
        case .rookie, .prospect, .sensation: true
        case .star: highestRank >= .eliteFour
        case .worldStar: belts >= 1
        case .legend: belts >= 3
        }
    }

    var requirement: String? {
        switch self {
        case .rookie, .prospect, .sensation: nil
        case .star: "reach the Elite Four"
        case .worldStar: "win a region's title"
        case .legend: "win three regions' titles"
        }
    }

    var next: FameTier? { FameTier(rawValue: rawValue + 1) }

    static func at(fame: Int, highestRank: LeagueRank, belts: Int) -> FameTier {
        var tier = FameTier.rookie
        for t in allCases {
            guard fame >= t.fame, t.earned(highestRank: highestRank, belts: belts) else { break }
            tier = t
        }
        return tier
    }

    static func < (a: FameTier, b: FameTier) -> Bool { a.rawValue < b.rawValue }
}

nonisolated enum Fame {
    /// What one result does to your fame. Harder opponents are worth more.
    static func points(_ f: LeagueFight) -> Int {
        let stars = f.stars ?? 1
        guard f.won else {
            switch f.kind {
            case .regular: return -3
            case .tough: return -6
            case .rival: return -8
            case .promotion: return -5
            case .title: return -15
            case .permanence: return -25
            case .worlds, .worldsFinal: return -5
            }
        }
        let base: Int = switch f.kind {
        case .regular: 1 + stars
        case .tough: 8 + stars
        case .rival: 10 + stars
        case .title: 40
        case .permanence: 15
        case .promotion: f.rank == .eliteFour ? 150 : 60
        case .worlds: 30 + stars
        case .worldsFinal: 200
        }
        return base + (f.isUpset ? 10 : 0)
    }

    /// How big a win is, to pick your best one.
    static func bigness(_ f: LeagueFight) -> Int {
        let kind: Int = switch f.kind {
        case .worldsFinal: 2_000
        case .promotion: f.rank == .eliteFour ? 1_000 : 600
        case .worlds: 450
        case .title: 400
        case .permanence: 250
        case .rival: 150
        case .tough: 100
        case .regular: 0
        }
        return kind + (f.stars ?? 1) * 10 + (f.foeLevel ?? 0) + (f.isUpset ? 60 : 0)
    }
}
