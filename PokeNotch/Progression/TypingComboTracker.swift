//
//  TypingComboTracker.swift
//  PokeNotch
//
//  Rolling-window detector for a typing "combo" — enough characters within a short
//  window. Drives the Fighting team buff. Pure, testable value logic.
//

import Foundation

nonisolated struct TypingComboTracker {
    static let windowSeconds: TimeInterval = 8
    static let threshold = 120
    /// Extra fraction of the batch's keyboard XP granted while a combo is active.
    static let comboReward = 0.25

    private var events: [(time: TimeInterval, count: Int)] = []

    mutating func record(_ count: Int, at time: TimeInterval) {
        guard count > 0 else { return }
        events.append((time, count))
        prune(before: time - Self.windowSeconds)
    }

    func charactersInWindow(now: TimeInterval) -> Int {
        events.filter { $0.time >= now - Self.windowSeconds }.reduce(0) { $0 + $1.count }
    }

    func isComboActive(now: TimeInterval) -> Bool {
        charactersInWindow(now: now) >= Self.threshold
    }

    private mutating func prune(before cutoff: TimeInterval) {
        events.removeAll { $0.time < cutoff }
    }
}
