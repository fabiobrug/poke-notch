//
//  EncounterMilestone.swift
//  PokeNotch
//
//  Productivity milestones that unlock encounters. Encounters trigger per source:
//  every N commits and every M characters, independently. Pure logic; the persisted
//  "last processed" value guarantees a restart never regenerates an encounter.
//

import Foundation

nonisolated struct EncounterMilestone: Sendable {
    let interval: Int

    init(interval: Int) {
        self.interval = max(1, interval)
    }

    /// Milestone thresholds newly crossed given the last processed count and the new
    /// total. e.g. interval 5, last 0, total 12 -> [5, 10].
    func newMilestones(last: Int, total: Int) -> [Int] {
        guard total > last else { return [] }
        let firstMultiple = (max(0, last) / interval) + 1
        let lastMultiple = total / interval
        guard lastMultiple >= firstMultiple else { return [] }
        return (firstMultiple...lastMultiple).map { $0 * interval }
    }
}
