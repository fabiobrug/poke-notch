//
//  LevelService.swift
//  PokeNotch
//
//  Our own simple XP curve (independent of the Pokémon games). Isolated and
//  configurable so the formula can change in one place.
//
//    xpToNext(level) = base + (level - 1) * step
//
//  Pure value logic — fully unit tested. Supports gaining several levels at once.
//

import Foundation

nonisolated struct LevelService: Sendable {
    let base: Int
    let step: Int
    let maxLevel: Int

    init(base: Int = 40, step: Int = 15, maxLevel: Int = 100) {
        self.base = base
        self.step = step
        self.maxLevel = maxLevel
    }

    /// XP required to advance from `level` to `level + 1`.
    func xpToNext(level: Int) -> Int {
        guard level >= 1, level < maxLevel else { return Int.max } // no next level at/after max
        return base + (level - 1) * step
    }

    /// Total cumulative XP required to reach `level` from level 1 (level 1 == 0).
    func cumulativeXP(toReach level: Int) -> Int {
        guard level > 1 else { return 0 }
        let capped = min(level, maxLevel)
        var total = 0
        for l in 1..<capped { total += xpToNext(level: l) }
        return total
    }

    struct Result: Sendable, Equatable {
        var level: Int
        var currentXP: Int
        var levelsGained: Int
        var reachedMax: Bool
    }

    /// Applies `xp` (>= 0) to a Pokémon at `level` with `currentXP` progress into
    /// the next level, cascading through multiple level-ups. At `maxLevel`,
    /// progress is pinned to 0 and extra XP is discarded.
    func apply(xp: Int, level: Int, currentXP: Int) -> Result {
        var level = max(1, min(level, maxLevel))
        var progress = max(0, currentXP)
        var gained = 0
        let addition = max(0, xp)

        if level >= maxLevel {
            return Result(level: maxLevel, currentXP: 0, levelsGained: 0, reachedMax: true)
        }

        progress += addition
        while level < maxLevel {
            let need = xpToNext(level: level)
            if progress >= need {
                progress -= need
                level += 1
                gained += 1
            } else {
                break
            }
        }

        if level >= maxLevel {
            progress = 0
        }
        return Result(level: level, currentXP: progress, levelsGained: gained, reachedMax: level >= maxLevel)
    }
}
