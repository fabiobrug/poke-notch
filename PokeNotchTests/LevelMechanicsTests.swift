//
//  LevelMechanicsTests.swift
//  PokeNotchTests
//

import Foundation
import Testing
@testable import PokeNotch

struct LevelMechanicsTests {
    private func mon(level: Int, stage: Int = 0) -> OwnedPokemon {
        OwnedPokemon(pokemonID: 1, speciesID: 1, name: "Test", level: level, currentEvolutionStage: stage)
    }

    @Test func companionMultiplierGrowsWithLevel() {
        let low = XPService.companionMultiplier(mon(level: 1))
        let high = XPService.companionMultiplier(mon(level: 40))
        #expect(high > low)
        // A fresh Lv.1 companion gives no bonus yet.
        #expect(low == 1.0)
    }

    @Test func companionMultiplierLevelPartIsCapped() {
        // Level 100 hits the +50% level cap; stage 0 so total is exactly 1.5.
        #expect(abs(XPService.companionMultiplier(mon(level: 100)) - 1.5) < 0.0001)
        // Beyond the cap the level part doesn't keep growing.
        #expect(XPService.companionMultiplier(mon(level: 200)) == XPService.companionMultiplier(mon(level: 100)))
    }

    @Test func evolutionStageAddsPermanentBonus() {
        let base = XPService.companionMultiplier(mon(level: 20, stage: 0))
        let evolved = XPService.companionMultiplier(mon(level: 20, stage: 2))
        #expect(evolved > base)
        #expect(abs((evolved - base) - 0.10) < 0.0001) // +5% per stage
    }

    @Test func catchupFactorRewardsFallingBehind() {
        #expect(XPService.catchupFactor(activeLevel: 10, memberLevel: 10) == 1.0)
        #expect(XPService.catchupFactor(activeLevel: 30, memberLevel: 10) > 1.0)
        // Capped at double, no matter how far behind.
        #expect(XPService.catchupFactor(activeLevel: 500, memberLevel: 1) == 1.0 + XPService.catchupCap)
    }
}
