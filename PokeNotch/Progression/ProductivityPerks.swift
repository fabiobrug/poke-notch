//
//  ProductivityPerks.swift
//  PokeNotch
//
//  Pure rules for the "make your Pokémon useful" layer: daily quests,
//  Pokédex completion bonus, candy (transfer / feed), healthy-break tracking and the
//  music "groove" bonus. No I/O — GameStore orchestrates, these are unit tested.
//

import Foundation

// MARK: - Daily quests

nonisolated enum QuestKind: String, Codable, Sendable {
    case typeCharacters, commits, catchPokemon, feedCandy, transfer
}

nonisolated struct DailyQuest: Identifiable, Sendable, Equatable {
    let id: String
    let kind: QuestKind
    let target: Int
    let candyReward: Int
    let xpReward: Int

    var title: String {
        switch kind {
        case .typeCharacters: "Type \(target.formatted()) characters"
        case .commits: target == 1 ? "Push 1 commit" : "Push \(target) commits"
        case .catchPokemon: target == 1 ? "Catch a Pokémon" : "Catch \(target) Pokémon"
        case .feedCandy: "Feed a candy"
        case .transfer: "Transfer a duplicate"
        }
    }

    var icon: String {
        switch kind {
        case .typeCharacters: "keyboard"
        case .commits: "arrow.triangle.branch"
        case .catchPokemon: "circle.circle.fill"
        case .feedCandy: "birthday.cake.fill"
        case .transfer: "arrow.left.arrow.right"
        }
    }
}

/// What the player did today, as seen by the quest board.
nonisolated struct QuestProgressSnapshot: Sendable {
    var characters = 0
    var commits = 0
    var catches = 0
    var fed = 0
    var transfers = 0

    func value(for kind: QuestKind) -> Int {
        switch kind {
        case .typeCharacters: characters
        case .commits: commits
        case .catchPokemon: catches
        case .feedCandy: fed
        case .transfer: transfers
        }
    }
}

nonisolated enum DailyQuestBoard {
    /// Reward tier for clearing all of today's quests.
    static let allClearTier: ExpeditionTier = .uncommon

    /// Three quests per day, deterministic for a given day (same board all day,
    /// across restarts): always one typing quest, one "ship it" quest and one
    /// "Pokémon care" quest.
    static func quests(for day: Date, calendar: Calendar = .current) -> [DailyQuest] {
        let year = calendar.component(.year, from: day)
        let dayIndex = calendar.ordinality(of: .day, in: .year, for: day) ?? 1
        let seed = year * 1000 + dayIndex
        var rng = SeededGenerator(seed: UInt64(seed))

        let charTargets = [2_000, 3_000, 5_000, 8_000]
        let chars = charTargets[Int(rng.next() % UInt64(charTargets.count))]
        let typing = DailyQuest(id: "type-\(chars)", kind: .typeCharacters, target: chars,
                                candyReward: 1 + chars / 3_000, xpReward: chars / 100)

        let ship: DailyQuest = {
            switch rng.next() % 3 {
            case 0: return DailyQuest(id: "commits-2", kind: .commits, target: 2, candyReward: 2, xpReward: 40)
            case 1: return DailyQuest(id: "commits-4", kind: .commits, target: 4, candyReward: 3, xpReward: 70)
            default: return DailyQuest(id: "commits-3", kind: .commits, target: 3, candyReward: 2, xpReward: 55)
            }
        }()

        let care: DailyQuest = {
            switch rng.next() % 3 {
            case 0: return DailyQuest(id: "catch-1", kind: .catchPokemon, target: 1, candyReward: 2, xpReward: 30)
            case 1: return DailyQuest(id: "feed-1", kind: .feedCandy, target: 1, candyReward: 1, xpReward: 30)
            default: return DailyQuest(id: "transfer-1", kind: .transfer, target: 1, candyReward: 2, xpReward: 20)
            }
        }()
        return [typing, ship, care]
    }
}

/// Tiny deterministic PRNG (SplitMix64) so quest boards are stable per day.
nonisolated struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Pokédex

nonisolated enum PokedexBonus {
    static let speciesPerStep = 10
    static let bonusPerStep = 0.01
    static let cap = 0.20

    /// Account-wide XP bonus from unique species registered: +1% per 10, cap +20%.
    static func bonus(uniqueSpecies: Int) -> Double {
        min(cap, bonusPerStep * Double(max(0, uniqueSpecies) / speciesPerStep))
    }

    /// Species count at which the next +1% unlocks (nil once capped).
    static func nextMilestone(uniqueSpecies: Int) -> Int? {
        guard bonus(uniqueSpecies: uniqueSpecies) < cap else { return nil }
        return (max(0, uniqueSpecies) / speciesPerStep + 1) * speciesPerStep
    }
}

// MARK: - Candy

nonisolated enum CandyRules {
    /// Candy from transferring a Pokémon: 1, +1 per 10 levels.
    static func transferValue(level: Int) -> Int { 1 + max(0, level) / 10 }

    /// Candy cost to feed a Pokémon one full level: 1, +1 per 10 levels.
    static func feedCost(level: Int) -> Int { 1 + max(0, level) / 10 }

    /// Given a species' copies, which ones are safe to transfer as duplicates.
    /// Protected copies (active/team/expedition/favorite/shiny) are always kept; if
    /// none is protected, the highest-level copy is kept.
    static func duplicatesToTransfer<T>(_ copies: [T], isProtected: (T) -> Bool, level: (T) -> Int) -> [T] {
        guard copies.count > 1 else { return [] }
        let free = copies.filter { !isProtected($0) }
        if free.count < copies.count { return free }
        let sorted = free.enumerated().sorted { a, b in
            level(a.element) != level(b.element) ? level(a.element) > level(b.element) : a.offset < b.offset
        }
        return sorted.dropFirst().map(\.element)
    }
}

// MARK: - Healthy breaks

/// Tracks continuous work blocks from keystroke times. After a long block
/// (≥ `workBlock`), stepping away for ≥ `breakGap` earns a "Rested" XP buff.
nonisolated struct BreakTracker: Sendable {
    static let workBlock: TimeInterval = 50 * 60
    static let breakGap: TimeInterval = 5 * 60
    static let restedDuration: TimeInterval = 30 * 60
    static let restedBonus = 0.10

    private(set) var blockStart: Date?
    private(set) var lastActivity: Date?

    /// Records activity. Returns true when this keystroke ends a well-earned break.
    mutating func record(at now: Date) -> Bool {
        defer { lastActivity = now }
        guard let last = lastActivity, let start = blockStart else {
            blockStart = now
            return false
        }
        if now.timeIntervalSince(last) >= Self.breakGap {
            let earned = last.timeIntervalSince(start) >= Self.workBlock
            blockStart = now
            return earned
        }
        return false
    }

    /// True while the user has been working non-stop for a full block.
    func needsBreak(now: Date) -> Bool {
        guard let start = blockStart, let last = lastActivity else { return false }
        return now.timeIntervalSince(last) < Self.breakGap && now.timeIntervalSince(start) >= Self.workBlock
    }

    /// Minutes worked in the current block (0 when idle).
    func minutesInBlock(now: Date) -> Int {
        guard let start = blockStart, let last = lastActivity,
              now.timeIntervalSince(last) < Self.breakGap else { return 0 }
        return Int(now.timeIntervalSince(start) / 60)
    }
}

// MARK: - Music groove

nonisolated enum GrooveBonus {
    static let perDancer = 0.03
    static let cap = 0.15

    /// Keyboard XP bonus while music plays: +3% per team member dancing, cap +15%.
    static func bonus(dancers: Int, isPlaying: Bool) -> Double {
        guard isPlaying else { return 0 }
        return min(cap, perDancer * Double(max(0, dancers)))
    }
}
