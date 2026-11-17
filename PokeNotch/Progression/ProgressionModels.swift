//
//  ProgressionModels.swift
//  PokeNotch
//
//  Value types for the XP system. Every XP grant flows through XPService.award(...)
//  as an XPTransaction so nothing double-counts.
//

import Foundation

nonisolated enum XPSource: String, Codable, Sendable, Hashable {
    case keyboard
    case githubCommit
    case bonus
}

nonisolated struct XPTransaction: Identifiable, Sendable, Hashable {
    let id: UUID
    let amount: Int
    let source: XPSource
    let date: Date
    let metadata: String?

    init(id: UUID = UUID(), amount: Int, source: XPSource, date: Date = Date(), metadata: String? = nil) {
        self.id = id
        self.amount = amount
        self.source = source
        self.date = date
        self.metadata = metadata
    }
}

/// Outcome of applying XP to the active Pokémon — drives level-up / evolution UI.
nonisolated struct XPAwardOutcome: Sendable, Equatable {
    var xpApplied: Int
    var newLevel: Int
    var levelsGained: Int
    var reachedMaxLevel: Bool

    var didLevelUp: Bool { levelsGained > 0 }

    static let none = XPAwardOutcome(xpApplied: 0, newLevel: 0, levelsGained: 0, reachedMaxLevel: false)
}
