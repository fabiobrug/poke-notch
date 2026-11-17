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
        /// Friendship needed (PokeNotch affection 0…255), nil = none.
        var minAffection: Int? = nil
        /// Time of day required ("day"/"night"/"dusk"), nil = any.
        var timeOfDay: String? = nil
    }

    func resolve(_ option: EvolutionOption) -> ResolvedRule {
        let time = option.timeOfDay
        // Native level-up with an explicit min level: use it directly (keeps its
        // time of day — Rockruff, Tyrunt, Amaura, Cosmoem…).
        if let minLevel = option.minLevel, minLevel > 0 {
            return ResolvedRule(requiredLevel: minLevel, originalTrigger: option.trigger ?? "level-up",
                                wasConverted: false, timeOfDay: time)
        }

        let trigger = option.trigger ?? ""
        // Friendship / affection: REAL now — PokeNotch tracks affection, so these
        // evolve at any level once the bond is strong enough (and at the right time
        // of day: Eevee → Espeon by day, Umbreon at night).
        if trigger == "level-up", option.minHappiness != nil || option.minAffection != nil {
            return ResolvedRule(requiredLevel: 1, originalTrigger: "friendship", wasConverted: false,
                                minAffection: BondRules.evolutionThreshold, timeOfDay: time)
        }
        if trigger == "trade" {
            return ResolvedRule(requiredLevel: tradeLevel, originalTrigger: "trade", wasConverted: true, timeOfDay: time)
        }
        if option.requiresItem || trigger == "use-item" {
            return ResolvedRule(requiredLevel: itemLevel, originalTrigger: "item", wasConverted: true, timeOfDay: time)
        }
        // Bare level-up with no explicit level (rare) or any other trigger.
        return ResolvedRule(requiredLevel: fallbackLevel, originalTrigger: trigger.isEmpty ? nil : trigger,
                            wasConverted: true, timeOfDay: time)
    }

    /// Whether a Pokémon qualifies for `rule` right now.
    static func qualifies(_ rule: ResolvedRule, level: Int, affection: Int, timeOfDay: TimeOfDay) -> Bool {
        guard level >= rule.requiredLevel else { return false }
        if let need = rule.minAffection, affection < need { return false }
        return timeOfDay.matches(apiValue: rule.timeOfDay)
    }
}
