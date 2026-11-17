//
//  KeyboardXPConverter.swift
//  PokeNotch
//
//  Pure conversion of accumulated character counts into XP, preserving the
//  leftover remainder. e.g. 250 chars @ 100/XP -> 2 XP, remainder 50.
//

import Foundation

nonisolated struct KeyboardXPConverter: Sendable {
    let charactersPerXP: Int

    init(charactersPerXP: Int) {
        self.charactersPerXP = max(1, charactersPerXP)
    }

    struct Result: Sendable, Equatable {
        var xp: Int
        var remainder: Int
    }

    /// Converts `buffer` (existing remainder) + `addedCharacters` into whole XP,
    /// returning the XP earned and the new remainder to carry forward.
    func convert(buffer: Int, addedCharacters: Int) -> Result {
        let total = max(0, buffer) + max(0, addedCharacters)
        let xp = total / charactersPerXP
        let remainder = total % charactersPerXP
        return Result(xp: xp, remainder: remainder)
    }
}
