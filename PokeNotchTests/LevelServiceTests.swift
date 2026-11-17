//
//  LevelServiceTests.swift
//  PokeNotchTests
//

import Testing
@testable import PokeNotch

struct LevelServiceTests {
    // Test the formula with explicit params (independent of the app's chosen default).
    let levels = LevelService(base: 100, step: 50, maxLevel: 100)

    @Test func curve() {
        #expect(levels.xpToNext(level: 1) == 100)
        #expect(levels.xpToNext(level: 2) == 150)
        #expect(levels.xpToNext(level: 3) == 200)
    }

    @Test func simpleLevelUp() {
        let r = levels.apply(xp: 100, level: 1, currentXP: 0)
        #expect(r.level == 2)
        #expect(r.currentXP == 0)
        #expect(r.levelsGained == 1)
    }

    @Test func partialProgressNoLevel() {
        let r = levels.apply(xp: 50, level: 1, currentXP: 0)
        #expect(r.level == 1)
        #expect(r.currentXP == 50)
        #expect(r.levelsGained == 0)
    }

    @Test func multipleLevelsAtOnce() {
        // L1 needs 100, L2 needs 150 -> 260 XP crosses two levels, 10 into L3.
        let r = levels.apply(xp: 260, level: 1, currentXP: 0)
        #expect(r.level == 3)
        #expect(r.currentXP == 10)
        #expect(r.levelsGained == 2)
    }

    @Test func remainderKeptAfterLevelUp() {
        // 80 progress + 30 = 110; crosses L1(100) with 10 left.
        let r = levels.apply(xp: 30, level: 1, currentXP: 80)
        #expect(r.level == 2)
        #expect(r.currentXP == 10)
        #expect(r.levelsGained == 1)
    }

    @Test func cannotExceedMaxLevel() {
        let atMax = levels.apply(xp: 9999, level: 100, currentXP: 0)
        #expect(atMax.level == 100)
        #expect(atMax.currentXP == 0)
        #expect(atMax.levelsGained == 0)
        #expect(atMax.reachedMax)

        let nearMax = levels.apply(xp: 999_999, level: 99, currentXP: 0)
        #expect(nearMax.level == 100)
        #expect(nearMax.currentXP == 0)
        #expect(nearMax.reachedMax)
    }

    @Test func negativeXPIsIgnored() {
        let r = levels.apply(xp: -100, level: 5, currentXP: 20)
        #expect(r.level == 5)
        #expect(r.currentXP == 20)
        #expect(r.levelsGained == 0)
    }
}

struct KeyboardXPConverterTests {
    @Test func convertsWithRemainder() {
        let c = KeyboardXPConverter(charactersPerXP: 100)
        let r = c.convert(buffer: 0, addedCharacters: 250)
        #expect(r.xp == 2)
        #expect(r.remainder == 50)
    }

    @Test func carriesBufferForward() {
        let c = KeyboardXPConverter(charactersPerXP: 100)
        let r = c.convert(buffer: 50, addedCharacters: 60)
        #expect(r.xp == 1)
        #expect(r.remainder == 10)
    }

    @Test func noCharactersNoXP() {
        let c = KeyboardXPConverter(charactersPerXP: 100)
        let r = c.convert(buffer: 30, addedCharacters: 0)
        #expect(r.xp == 0)
        #expect(r.remainder == 30)
    }
}
