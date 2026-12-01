//
//  TeamBonusTests.swift
//  PokeNotchTests
//

import Testing
@testable import PokeNotch

struct TeamBonusTests {
    private func member(_ level: Int, _ types: [String], legendary: Bool = false) -> TeamMemberSnapshot {
        TeamMemberSnapshot(level: level, types: types, isLegendary: legendary)
    }

    @Test func emptyTeamIsNeutral() {
        let bonus = TeamBonusCalculator.compute(team: [])
        #expect(bonus == .none)
        #expect(bonus.keyboardMultiplier == 1)
        #expect(bonus.sharedXPFraction == 0)
    }

    @Test func singleOfATypeGivesNoTypeSynergy() {
        // One electric + one psychic (both keyboard types) — but only 1 of each, so
        // no pair is activated: keyboard and commit get only the size/level base.
        let bonus = TeamBonusCalculator.compute(team: [member(5, ["electric"]), member(5, ["psychic"])])
        #expect(bonus.keyboardMultiplier == bonus.commitMultiplier)
        #expect(TeamBonusCalculator.synergies(team: [member(5, ["electric"]), member(5, ["psychic"])]).isEmpty)
    }

    @Test func twoOfAKeyboardTypeBoostsKeyboardMore() {
        let bonus = TeamBonusCalculator.compute(team: [member(5, ["electric"]), member(5, ["electric"])])
        #expect(bonus.keyboardMultiplier > bonus.commitMultiplier)
    }

    @Test func twoOfACommitTypeBoostsCommitMore() {
        let bonus = TeamBonusCalculator.compute(team: [member(5, ["steel"]), member(5, ["steel"])])
        #expect(bonus.commitMultiplier > bonus.keyboardMultiplier)
    }

    @Test func sharedTypeGoesBeyondBase() {
        let base = TeamBonusCalculator.compute(team: [member(5, ["electric"]), member(5, ["electric"])])
        let shared = TeamBonusCalculator.compute(team: [member(5, ["water"]), member(5, ["water"])])
        #expect(base.sharedXPFraction == TeamBonusCalculator.baseSharedFraction)
        #expect(shared.sharedXPFraction > TeamBonusCalculator.baseSharedFraction)
    }

    @Test func legendaryAmplifiesBuffs() {
        // Same team, same members — one flagged legendary. Legendary boosts the buffs.
        let plain = TeamBonusCalculator.compute(team: [member(5, ["electric"]), member(5, ["electric"])])
        let leg = TeamBonusCalculator.compute(team: [member(5, ["electric"], legendary: true), member(5, ["electric"])])
        #expect(leg.legendaryBoosted)
        #expect(!plain.legendaryBoosted)
        #expect(leg.keyboardMultiplier > plain.keyboardMultiplier)
        #expect(leg.commitMultiplier > plain.commitMultiplier)
    }

    @Test func synergiesListActivatedTypesOnly() {
        let syn = TeamBonusCalculator.synergies(team: [
            member(5, ["water"]), member(5, ["water", "flying"]), member(5, ["electric"]),
        ])
        // water appears twice -> activated; electric only once -> not; flying only once -> not.
        #expect(syn.map(\.type) == ["water"])
        #expect(syn.first?.category == .shared)
        #expect(syn.first?.count == 2)
    }

    @Test func biggerTeamBoostsMore() {
        let small = TeamBonusCalculator.compute(team: [member(5, ["normal"])])
        let big = TeamBonusCalculator.compute(team: Array(repeating: member(5, ["normal"]), count: 5))
        #expect(big.keyboardMultiplier > small.keyboardMultiplier)
    }

    // MARK: - Special per-type effects

    @Test func dragonPairGivesAllXPMultiplier() {
        let bonus = TeamBonusCalculator.compute(team: [member(5, ["dragon"]), member(5, ["dragon"])])
        #expect(bonus.allXPMultiplier > 1)
        // Dragon is also a commit type, so commit is boosted too.
        #expect(bonus.commitMultiplier > 1)
    }

    @Test func ghostOrDarkPairGivesShinyLuck() {
        let ghost = TeamBonusCalculator.compute(team: [member(5, ["ghost"]), member(5, ["ghost"])])
        #expect(ghost.shinyLuckBonus > 0)
        // A single ghost + single dark does NOT activate (needs 2 of the same type).
        let mixed = TeamBonusCalculator.compute(team: [member(5, ["ghost"]), member(5, ["dark"])])
        #expect(mixed.shinyLuckBonus == 0)
    }

    @Test func steelPairGivesCaptureBonus() {
        let bonus = TeamBonusCalculator.compute(team: [member(5, ["steel"]), member(5, ["steel"])])
        #expect(bonus.captureBonus > 0)
    }

    @Test func icePairSpeedsUpExpeditions() {
        let bonus = TeamBonusCalculator.compute(team: [member(5, ["ice"]), member(5, ["ice"])])
        #expect(bonus.expeditionSpeedup > 0)
    }

    @Test func encounterTypePairGivesEncounterRate() {
        let bonus = TeamBonusCalculator.compute(team: [member(5, ["fire"]), member(5, ["fire"])])
        #expect(bonus.encounterRateBonus > 0.02 * 2) // above the plain size-based amount
    }

    @Test func trioIsStrongerThanPair() {
        let pair = TeamBonusCalculator.compute(team: Array(repeating: member(1, ["electric"]), count: 2))
        let trio = TeamBonusCalculator.compute(team: Array(repeating: member(1, ["electric"]), count: 3))
        // More keyboard buff from the "storm", beyond just the extra body's size bonus.
        #expect(trio.keyboardMultiplier > pair.keyboardMultiplier + 0.02)
    }

    @Test func legendaryAmplifiesSpecialEffectsToo() {
        let plain = TeamBonusCalculator.compute(team: [member(5, ["steel"]), member(5, ["steel"])])
        let leg = TeamBonusCalculator.compute(team: [member(5, ["steel"], legendary: true), member(5, ["steel"])])
        #expect(leg.captureBonus > plain.captureBonus)
    }

    @Test func neutralTeamHasNoSpecials() {
        let bonus = TeamBonusCalculator.compute(team: [member(5, ["water"]), member(5, ["grass"])])
        #expect(bonus.allXPMultiplier == 1)
        #expect(bonus.shinyLuckBonus == 0)
        #expect(bonus.captureBonus == 0)
        #expect(bonus.expeditionSpeedup == 0)
        #expect(bonus.captureAttemptsBonus == 0)
    }

    // MARK: - Composition + flag buffs

    @Test func fullSquadAmplifiesBuffs() {
        let five = Array(repeating: member(5, ["electric"]), count: 5)
        let six = Array(repeating: member(5, ["electric"]), count: 6)
        let bFive = TeamBonusCalculator.compute(team: five)
        let bSix = TeamBonusCalculator.compute(team: six)
        #expect(!bFive.fullTeam)
        #expect(bSix.fullTeam)
        // The 6/6 factor pushes the keyboard buff above just adding one more body.
        #expect(bSix.keyboardMultiplier > bFive.keyboardMultiplier)
    }

    @Test func diverseSquadGetsBalanceBonus() {
        let types = ["electric", "steel", "grass", "fire", "ghost", "ice"]
        let diverse = TeamBonusCalculator.compute(team: types.map { member(5, [$0]) })
        #expect(diverse.diverse)
        // A same-size mono squad (no diversity) has a smaller keyboard buff base.
        let mono = TeamBonusCalculator.compute(team: Array(repeating: member(5, ["psychic"]), count: 6))
        #expect(!mono.diverse)
        #expect(diverse.commitMultiplier > 1)
    }

    @Test func normalGivesVersatilityAcrossCategories() {
        let bonus = TeamBonusCalculator.compute(team: [member(5, ["normal"]), member(5, ["normal"])])
        // Spread to both keyboard and commit equally (no single-category tilt).
        #expect(bonus.keyboardMultiplier > 1)
        #expect(bonus.commitMultiplier > 1)
        #expect(abs(bonus.keyboardMultiplier - bonus.commitMultiplier) < 0.0001)
        #expect(TeamBonusCalculator.category(for: "normal") == .versatility)
    }

    @Test func bugGivesExtraSharedBeyondPlainSharedType() {
        let bug = TeamBonusCalculator.compute(team: [member(5, ["bug"]), member(5, ["bug"])])
        let grass = TeamBonusCalculator.compute(team: [member(5, ["grass"]), member(5, ["grass"])])
        // Bug is a shared type AND adds extra shared on top.
        #expect(bug.sharedXPFraction > grass.sharedXPFraction)
    }

    @Test func groundAddsEncounterChance() {
        let ground = TeamBonusCalculator.compute(team: [member(5, ["ground"]), member(5, ["ground"])])
        // Ground isn't an encounter type, but grants bonus-encounter chance anyway.
        #expect(ground.encounterRateBonus > 0.02 * 2)
    }

    @Test func typeFlagsToggle() {
        let combo = TeamBonusCalculator.compute(team: [member(5, ["fighting"]), member(5, ["fighting"])])
        #expect(combo.comboEnabled)
        let trickle = TeamBonusCalculator.compute(team: [member(5, ["poison"]), member(5, ["poison"])])
        #expect(trickle.trickleEnabled)
        let buffer = TeamBonusCalculator.compute(team: [member(5, ["rock"]), member(5, ["rock"])])
        #expect(buffer.preservesBuffer)
        let none = TeamBonusCalculator.compute(team: [member(5, ["water"]), member(5, ["grass"])])
        #expect(!none.comboEnabled && !none.trickleEnabled && !none.preservesBuffer)
    }

    @Test func higherLevelTeamBuffsMore() {
        // Same composition, higher levels → stronger buffs (avg-level + synergy scaling).
        let low = TeamBonusCalculator.compute(team: [member(1, ["electric"]), member(1, ["electric"])])
        let high = TeamBonusCalculator.compute(team: [member(50, ["electric"]), member(50, ["electric"])])
        #expect(high.keyboardMultiplier > low.keyboardMultiplier)
    }

    @Test func multipliersAreCapped() {
        // A maxed, legendary, full, trio squad still can't exceed the hard cap.
        let team = Array(repeating: member(50, ["electric"], legendary: false), count: 5)
            + [member(50, ["electric"], legendary: true)]
        let bonus = TeamBonusCalculator.compute(team: team)
        #expect(bonus.keyboardMultiplier <= TeamBonusCalculator.maxKeyboardMultiplier)
        #expect(bonus.commitMultiplier <= TeamBonusCalculator.maxXPMultiplier)
    }

    @Test func fairyPairGivesOneExtraAttemptCappedAtOne() {
        let two = TeamBonusCalculator.compute(team: [member(5, ["fairy"]), member(5, ["fairy"])])
        #expect(two.captureAttemptsBonus == 1)
        // Never more than +1, even with a trio or a legendary (kept balanced).
        let trioLegendary = TeamBonusCalculator.compute(team: [
            member(5, ["fairy"], legendary: true), member(5, ["fairy"]), member(5, ["fairy"]),
        ])
        #expect(trioLegendary.captureAttemptsBonus == 1)
        // A single fairy doesn't activate it.
        let one = TeamBonusCalculator.compute(team: [member(5, ["fairy"]), member(5, ["water"])])
        #expect(one.captureAttemptsBonus == 0)
    }
}
