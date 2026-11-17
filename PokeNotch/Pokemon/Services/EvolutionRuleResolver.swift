//
//  EvolutionRuleResolver.swift
//  PokeNotch
//
//  Translates traditional Pokémon evolution rules (from the PokéAPI) into rules
//  that make sense in PokeNotch, where progress is level-based. Anything that can't
//  map to a mechanic PokeNotch has (trade, items, friendship, time, location…) is
//  converted into a level requirement so evolution is never blocked indefinitely.
//
//  Pure value logic — unit tested.
//

import Foundation

nonisolated struct EvolutionRuleResolver: Sendable {
    /// Synthesized level requirements for non-level triggers (configurable).
    var tradeLevel: Int
    var itemLevel: Int
    var friendshipLevel: Int
    var fallbackLevel: Int

    init(tradeLevel: Int = 36, itemLevel: Int = 30, friendshipLevel: Int = 25, fallbackLevel: Int = 40) {
        self.tradeLevel = tradeLevel
        self.itemLevel = itemLevel
        self.friendshipLevel = friendshipLevel
        self.fallbackLevel = fallbackLevel
    }

    struct ResolvedRule: Sendable, Equatable {
        let requiredLevel: Int
        /// Original PokéAPI trigger, kept for display/telemetry-free UI copy.
        let originalTrigger: String?
        /// True when the rule was synthesized (not a native level-up).
        let wasConverted: Bool
    }

    func resolve(_ option: EvolutionOption) -> ResolvedRule {
        // Native level-up with an explicit min level: use it directly.
        if let minLevel = option.minLevel, minLevel > 0 {
            return ResolvedRule(requiredLevel: minLevel, originalTrigger: option.trigger ?? "level-up", wasConverted: false)
        }

        let trigger = option.trigger ?? ""
        // Friendship (level-up with a happiness threshold) -> activity/level proxy.
        if trigger == "level-up", option.minHappiness != nil {
            return ResolvedRule(requiredLevel: friendshipLevel, originalTrigger: "friendship", wasConverted: true)
        }
        if trigger == "trade" {
            return ResolvedRule(requiredLevel: tradeLevel, originalTrigger: "trade", wasConverted: true)
        }
        if option.requiresItem || trigger == "use-item" {
            return ResolvedRule(requiredLevel: itemLevel, originalTrigger: "item", wasConverted: true)
        }
        // Bare level-up with no explicit level (rare) or any other trigger.
        return ResolvedRule(requiredLevel: fallbackLevel, originalTrigger: trigger.isEmpty ? nil : trigger, wasConverted: true)
    }
}
