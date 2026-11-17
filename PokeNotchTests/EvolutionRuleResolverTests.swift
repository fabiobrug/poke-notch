//
//  EvolutionRuleResolverTests.swift
//  PokeNotchTests
//

import Testing
@testable import PokeNotch

struct EvolutionRuleResolverTests {
    let resolver = EvolutionRuleResolver() // trade 36, item 30, friendship 25, fallback 40

    private func option(minLevel: Int? = nil, trigger: String? = nil,
                        requiresItem: Bool = false, minHappiness: Int? = nil) -> EvolutionOption {
        EvolutionOption(toSpeciesName: "x", toSpeciesID: 2, minLevel: minLevel,
                        trigger: trigger, requiresItem: requiresItem, minHappiness: minHappiness)
    }

    @Test func nativeLevelUpUsesMinLevel() {
        let rule = resolver.resolve(option(minLevel: 16, trigger: "level-up"))
        #expect(rule.requiredLevel == 16)
        #expect(rule.wasConverted == false)
    }

    @Test func tradeConvertsToLevel() {
        let rule = resolver.resolve(option(trigger: "trade"))
        #expect(rule.requiredLevel == 36)
        #expect(rule.wasConverted)
        #expect(rule.originalTrigger == "trade")
    }

    @Test func itemConvertsToLevel() {
        let rule = resolver.resolve(option(trigger: "use-item", requiresItem: true))
        #expect(rule.requiredLevel == 30)
        #expect(rule.originalTrigger == "item")
    }

    @Test func friendshipIsRealNow() {
        let rule = resolver.resolve(option(trigger: "level-up", minHappiness: 220))
        #expect(rule.requiredLevel == 1)
        #expect(rule.minAffection == BondRules.evolutionThreshold)
        #expect(rule.wasConverted == false)
        #expect(rule.originalTrigger == "friendship")
    }

    @Test func unknownTriggerFallsBack() {
        let rule = resolver.resolve(option(trigger: "spin"))
        #expect(rule.requiredLevel == 40)
        #expect(rule.wasConverted)
    }
}
