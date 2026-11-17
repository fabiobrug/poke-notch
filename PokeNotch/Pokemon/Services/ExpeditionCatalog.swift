//
//  ExpeditionCatalog.swift
//  PokeNotch
//
//  Expeditions are goal-based challenges: complete real work (commits or characters)
//  within a time limit and the team returns with an encounter. Harder expeditions
//  (more members, bigger goals) reward rarer Pokémon.
//

import Foundation

nonisolated enum ExpeditionGoalKind: String, Codable, Sendable {
    case commits
    case characters

    var label: String { self == .commits ? "commits" : "characters" }
}

nonisolated enum ExpeditionTier: Int, Codable, Sendable, Comparable, CaseIterable {
    case common = 0, uncommon, rare, legendary

    static func < (lhs: ExpeditionTier, rhs: ExpeditionTier) -> Bool { lhs.rawValue < rhs.rawValue }

    var label: String {
        switch self {
        case .common: "Common"
        case .uncommon: "Uncommon"
        case .rare: "Rare"
        case .legendary: "Legendary"
        }
    }

    /// Chance the reward is a legendary.
    var legendaryChance: Double {
        switch self {
        case .common: 0.0
        case .uncommon: 0.05
        case .rare: 0.30
        case .legendary: 1.0
        }
    }

    /// Divisor applied to the shiny odds (higher tier = better shiny chance).
    var shinyBoost: Int {
        switch self {
        case .common: 1
        case .uncommon: 2
        case .rare: 4
        case .legendary: 8
        }
    }

    /// Bonus XP granted to every member on a successful expedition.
    var rewardXP: Int {
        switch self {
        case .common: 100
        case .uncommon: 250
        case .rare: 600
        case .legendary: 1200
        }
    }

    /// Team members required to send this expedition.
    var requiredMembers: Int {
        switch self {
        case .common: 1
        case .uncommon: 2
        case .rare: 3
        case .legendary: 4
        }
    }

    /// Minimum average team level to unlock this tier.
    var minAvgLevel: Int {
        switch self {
        case .common: 1
        case .uncommon: 5
        case .rare: 12
        case .legendary: 20
        }
    }
}

nonisolated struct ExpeditionType: Identifiable, Sendable, Hashable {
    let id: String
    let name: String
    let tier: ExpeditionTier
    let goalKind: ExpeditionGoalKind
    let goalAmount: Int
    let timeLimit: TimeInterval

    var requiredMembers: Int { tier.requiredMembers }

    var goalDescription: String {
        "\(goalAmount) \(goalKind.label) in \(Self.formatDuration(timeLimit))"
    }

    static func formatDuration(_ seconds: TimeInterval) -> String {
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        if h > 0 && m > 0 { return "\(h)h \(m)m" }
        if h > 0 { return "\(h)h" }
        return "\(m)m"
    }
}

/// Companion level milestones that each grant one guaranteed reward encounter.
/// Pure selection logic (dedup via the last-awarded milestone). Unit tested.
nonisolated enum LevelMilestone {
    static let all: [(level: Int, tier: ExpeditionTier)] = [
        (10, .common), (25, .uncommon), (50, .rare), (75, .rare), (100, .legendary),
    ]

    /// The highest milestone reached at `level` that hasn't been awarded yet (nil if none).
    static func reward(level: Int, lastAwarded: Int) -> (level: Int, tier: ExpeditionTier)? {
        var reached: (level: Int, tier: ExpeditionTier)?
        for milestone in all where milestone.level <= level && milestone.level > lastAwarded {
            reached = milestone
        }
        return reached
    }
}

nonisolated enum ExpeditionCatalog {
    static let all: [ExpeditionType] = [
        ExpeditionType(id: "scout", name: "Scout", tier: .common,
                       goalKind: .commits, goalAmount: 1, timeLimit: 2 * 3600),
        ExpeditionType(id: "patrol", name: "Patrol", tier: .common,
                       goalKind: .characters, goalAmount: 1500, timeLimit: 2 * 3600),
        ExpeditionType(id: "trek", name: "Trek", tier: .uncommon,
                       goalKind: .commits, goalAmount: 2, timeLimit: 3 * 3600),
        ExpeditionType(id: "hunt", name: "Hunt", tier: .uncommon,
                       goalKind: .characters, goalAmount: 4000, timeLimit: 3 * 3600),
        ExpeditionType(id: "delve", name: "Delve", tier: .rare,
                       goalKind: .commits, goalAmount: 4, timeLimit: 4 * 3600),
        ExpeditionType(id: "odyssey", name: "Odyssey", tier: .rare,
                       goalKind: .characters, goalAmount: 10000, timeLimit: 4 * 3600),
        ExpeditionType(id: "legendary-quest", name: "Legendary Quest", tier: .legendary,
                       goalKind: .commits, goalAmount: 6, timeLimit: 6 * 3600),
    ]

    static func type(id: String) -> ExpeditionType? { all.first { $0.id == id } }
}

/// Live status of an active expedition. Pure value logic — unit tested.
nonisolated struct ExpeditionStatus: Sendable, Equatable {
    let progress: Int
    let goal: Int
    let isExpired: Bool
    /// True once the goal was met (in time). Once complete it stays complete.
    let isComplete: Bool
    let remaining: TimeInterval

    var fraction: Double { goal <= 0 ? 1 : min(1, Double(progress) / Double(goal)) }
    /// Failed = time ran out before completing.
    var isFailed: Bool { isExpired && !isComplete }
}

nonisolated enum ExpeditionEvaluator {
    static func status(
        goalAmount: Int,
        startCount: Int,
        currentCount: Int,
        completedAt: Date?,
        startedAt: Date,
        timeLimit: TimeInterval,
        now: Date = Date()
    ) -> ExpeditionStatus {
        let progress = max(0, currentCount - startCount)
        let deadline = startedAt.addingTimeInterval(timeLimit)
        let expired = now >= deadline
        // Complete if it was recorded complete, or the goal is met right now within time.
        let complete = completedAt != nil || (progress >= goalAmount && !expired)
        return ExpeditionStatus(
            progress: min(progress, goalAmount),
            goal: goalAmount,
            isExpired: expired,
            isComplete: complete,
            remaining: max(0, deadline.timeIntervalSince(now))
        )
    }
}
