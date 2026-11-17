//
//  EncounterTests.swift
//  PokeNotchTests
//

import Testing
@testable import PokeNotch

struct EncounterMilestoneTests {
    // e.g. one encounter every 5 commits.
    let milestone = EncounterMilestone(interval: 5)

    @Test func crossingMultipleMilestones() {
        #expect(milestone.newMilestones(last: 0, total: 12) == [5, 10])
    }

    @Test func firstMilestone() {
        #expect(milestone.newMilestones(last: 0, total: 5) == [5])
        #expect(milestone.newMilestones(last: 4, total: 5) == [5])
    }

    @Test func noNewMilestone() {
        #expect(milestone.newMilestones(last: 10, total: 12) == [])
        #expect(milestone.newMilestones(last: 5, total: 5) == [])
    }

    @Test func restartDoesNotDuplicate() {
        // Already processed up to 10; a restart with the same total yields nothing.
        #expect(milestone.newMilestones(last: 10, total: 10) == [])
    }

    @Test func charactersInterval() {
        // Every 5000 characters.
        let chars = EncounterMilestone(interval: 5000)
        #expect(chars.newMilestones(last: 0, total: 12000) == [5000, 10000])
    }
}

struct PokemonPoolTests {
    @Test func genOneStaysInRangeAndExcludesLegendaries() {
        let pool = PokemonPool(maxGeneration: 1)
        // Uniform pick (rarityRoll above legendary chance) must be a non-legendary id 1...151.
        for roll in stride(from: 0.0, to: 1.0, by: 0.05) {
            let id = pool.pick(rarityRoll: 0.9, indexRoll: roll)
            #expect(id >= 1 && id <= 151)
            #expect(!PokemonPool.legendaryIDs.contains(id))
        }
    }

    @Test func legendaryBucketWhenVeryRareRoll() {
        // A low rarity roll (< 3%) yields a legendary — the fun surprise chance.
        let pool = PokemonPool(maxGeneration: 1)
        let id = pool.pick(rarityRoll: 0.001, indexRoll: 0.0)
        #expect(PokemonPool.legendaryIDs.contains(id))
    }

    @Test func higherGenerationsExpandRange() {
        let gen3 = PokemonPool(maxGeneration: 3)
        let maxAllowed = gen3.allowed.max() ?? 0
        #expect(maxAllowed <= 386)
        #expect(gen3.allowed.contains(252)) // Treecko (gen 3)
    }

    @Test func indexRollBounds() {
        let pool = PokemonPool(maxGeneration: 1)
        // indexRoll of exactly 1.0 must not go out of bounds.
        let id = pool.pick(rarityRoll: 0.9, indexRoll: 0.999999)
        #expect(id >= 1 && id <= 151)
    }

    @Test func pickLegendaryReturnsLegendary() {
        let pool = PokemonPool(maxGeneration: 1)
        let id = pool.pickLegendary(indexRoll: 0.5)
        #expect(id != nil)
        #expect(PokemonPool.legendaryIDs.contains(id!))
    }
}
