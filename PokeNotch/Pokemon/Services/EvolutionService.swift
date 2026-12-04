//
//  EvolutionService.swift
//  PokeNotch
//
//  Determines when an owned Pokémon can evolve (using the PokéAPI evolution chain,
//  cached) and performs the evolution: swap species, cache the new sprite, persist.
//  Evolution is never automatic — the UI always asks first.
//

import Foundation
import SwiftData
import os

nonisolated struct EvolutionCandidate: Sendable, Equatable, Identifiable {
    var id: Int { toSpeciesID }
    let toSpeciesID: Int
    let toSpeciesName: String
    let requiredLevel: Int
    let originalTrigger: String?
    let wasConverted: Bool
    var minAffection: Int? = nil
    var timeOfDay: String? = nil
    /// The regional variety it becomes ("ninetales-alola"); nil = default form.
    var toFormName: String? = nil
    /// The regional form it may become instead (see RegionalForms.evolvesRegionally).
    var regionalFormName: String? = nil

    /// What to resolve in the PokéAPI to get the evolved Pokémon.
    var resolveKey: String { toFormName ?? String(toSpeciesID) }

    /// What the evolution prompt calls it: "Ninetales", "Alolan Ninetales".
    var displayName: String {
        RegionalForms.displayName(speciesName: toSpeciesName.capitalized, formName: toFormName)
    }

    var rule: EvolutionRuleResolver.ResolvedRule {
        EvolutionRuleResolver.ResolvedRule(requiredLevel: requiredLevel, originalTrigger: originalTrigger,
                                           wasConverted: wasConverted, minAffection: minAffection, timeOfDay: timeOfDay)
    }

    /// Short "how" line for the prompt ("Friendship · Night").
    var requirementLabel: String? {
        var parts: [String] = []
        if minAffection != nil { parts.append("Friendship") }
        if let timeOfDay, !timeOfDay.isEmpty { parts.append(timeOfDay.capitalized) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// What a Pokémon can become now, and what it could become if you wait.
nonisolated struct EvolutionOutlook: Sendable, Equatable {
    var ready: [EvolutionCandidate] = []
    /// "Scizor at Lv 36"; nil when there's nothing else to wait for.
    var wait: String? = nil

    init(_ candidates: [EvolutionCandidate] = [], level: Int = 1, affection: Int = 0, timeOfDay: TimeOfDay = .day) {
        var groups: [(needs: String, level: Int, names: [String])] = []
        for candidate in candidates {
            let rule = candidate.rule
            if EvolutionRuleResolver.qualifies(rule, level: level, affection: affection, timeOfDay: timeOfDay) {
                ready.append(candidate)
                continue
            }
            let needs = Self.missing(rule, level: level, affection: affection, timeOfDay: timeOfDay)
            if let i = groups.firstIndex(where: { $0.needs == needs }) {
                groups[i].names.append(candidate.displayName)
            } else {
                groups.append((needs, max(level, rule.requiredLevel), [candidate.displayName]))
            }
        }
        guard !groups.isEmpty else { return }
        // The closest ones first (ties keep the PokéAPI's order).
        let sorted = groups.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }
        wait = sorted.map { "\(Self.either($0.element.names)) \($0.element.needs)" }.joined(separator: " · ")
    }

    /// What's still missing: "at Lv 36", "at night with friendship 160".
    private static func missing(_ rule: EvolutionRuleResolver.ResolvedRule, level: Int, affection: Int,
                                timeOfDay: TimeOfDay) -> String {
        var parts: [String] = []
        if level < rule.requiredLevel { parts.append("at Lv \(rule.requiredLevel)") }
        if !timeOfDay.matches(apiValue: rule.timeOfDay), let time = rule.timeOfDay?.lowercased() {
            parts.append(time == "day" ? "by day" : "at \(time)")
        }
        if let need = rule.minAffection, affection < need { parts.append("with friendship \(need)") }
        return parts.joined(separator: " ")
    }

    /// "Vaporeon, Jolteon or Flareon".
    private static func either(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " or " + last
    }
}

/// What the evolution rules need to know about a Pokémon. Copied before looking
/// anything up, so one released meanwhile is never read.
nonisolated struct EvolutionSubject: Sendable, Equatable {
    let id: UUID
    let pokemonID: Int
    let speciesID: Int
    let level: Int
}

extension EvolutionSubject {
    @MainActor
    init(_ mon: OwnedPokemon) {
        self.init(id: mon.uuid, pokemonID: mon.pokemonID, speciesID: mon.speciesID, level: mon.level)
    }
}

/// A Pokémon that can evolve right now.
nonisolated struct ReadyEvolution: Sendable, Equatable, Identifiable {
    let id: UUID
    let level: Int
    let outlook: EvolutionOutlook
}

@MainActor
final class EvolutionService {
    private let repository: PokemonRepository
    private let resolver: EvolutionRuleResolver

    init(repository: PokemonRepository, resolver: EvolutionRuleResolver = EvolutionRuleResolver()) {
        self.repository = repository
        self.resolver = resolver
    }

    /// All next-step evolutions for a species (branching supported), with resolved
    /// PokeNotch level requirements. `form` is the PokéAPI slug of a regional
    /// form ("vulpix-alola"), which only follows its own regional paths; nil =
    /// the default form. Empty for final forms or on network failure.
    func candidates(speciesID: Int, form: String? = nil) async -> [EvolutionCandidate] {
        // Look up the chain by species id (robust to display-name quirks).
        guard let graph = try? await repository.evolutionGraph(forSpecies: String(speciesID)) else {
            return []
        }
        let options = graph.options(fromSpeciesID: speciesID, form: form)
        return options.map { option in
            let rule = resolver.resolve(option)
            return EvolutionCandidate(
                toSpeciesID: option.toSpeciesID ?? -1,
                toSpeciesName: option.toSpeciesName,
                requiredLevel: rule.requiredLevel,
                originalTrigger: rule.originalTrigger,
                wasConverted: rule.wasConverted,
                minAffection: rule.minAffection,
                timeOfDay: rule.timeOfDay,
                toFormName: option.toFormName,
                regionalFormName: option.regionalFormName
            )
        }
        .filter { $0.toSpeciesID > 0 }
    }

    /// Every next-step evolution of this Pokémon's own form (regional forms keep
    /// to their regional line). Empty when its form can't be identified offline,
    /// so a regional form never evolves down the default line by mistake.
    /// A default form that can evolve into a regional one (Pikachu → Alolan Raichu)
    /// or a look the games give by nature (Toxel → Low Key Toxtricity) does so by
    /// its own fixed roll, so the prompt already shows what it becomes.
    func candidates(for pokemon: EvolutionSubject) async -> [EvolutionCandidate] {
        guard RegionalForms.isAlternateForm(pokemonID: pokemon.pokemonID) else {
            return Self.rolledForms(await candidates(speciesID: pokemon.speciesID), pokemon: pokemon.id)
        }
        guard let form = await repository.formName(pokemonID: pokemon.pokemonID, speciesID: pokemon.speciesID) else {
            return []
        }
        return await candidates(speciesID: pokemon.speciesID, form: form)
    }

    /// Each default-form candidate with the look this Pokémon's fixed rolls give it:
    /// its regional form (RegionalForms.evolvesRegionally), else a hidden one
    /// (HiddenForms), else the usual form.
    nonisolated static func rolledForms(_ candidates: [EvolutionCandidate], pokemon id: UUID) -> [EvolutionCandidate] {
        candidates.map { candidate in
            guard candidate.toFormName == nil else { return candidate }
            var c = candidate
            if let regional = candidate.regionalFormName, RegionalForms.evolvesRegionally(pokemon: id, into: regional) {
                c.toFormName = regional
            } else if let hidden = HiddenForms.form(for: id, becoming: candidate.toSpeciesID) {
                c.toFormName = hidden
            }
            return c
        }
    }

    func candidates(for pokemon: OwnedPokemon) async -> [EvolutionCandidate] {
        await candidates(for: EvolutionSubject(pokemon))
    }

    /// Candidates the Pokémon currently qualifies for (level, friendship, time of day).
    func eligibleCandidates(for pokemon: OwnedPokemon, affection: Int = BondRules.maxAffection,
                            now: Date = Date()) async -> [EvolutionCandidate] {
        await outlook(for: EvolutionSubject(pokemon), affection: affection, now: now).ready
    }

    /// The evolutions it qualifies for, and the ones it would get by waiting.
    func outlook(for pokemon: EvolutionSubject, affection: Int = BondRules.maxAffection,
                 now: Date = Date()) async -> EvolutionOutlook {
        let all = await candidates(for: pokemon)
        return EvolutionOutlook(all, level: pokemon.level, affection: affection, timeOfDay: TimeOfDay.at(now))
    }

    /// Performs the evolution into `candidate`: resolves the new form, caches its
    /// sprite, and updates the OwnedPokemon in place (keeping level/XP/identity).
    @discardableResult
    func evolve(_ pokemon: OwnedPokemon, to candidate: EvolutionCandidate, in context: ModelContext) async -> Bool {
        // A regional line resolves its own variety ("ninetales-alola"); never fall
        // back to the default form, or an Alolan Vulpix would become a Kanto Ninetales.
        guard let resolved = try? await repository.resolve(idOrName: candidate.resolveKey, shiny: pokemon.isShiny) else {
            Log.pokemon.error("evolution resolve failed for \(candidate.resolveKey, privacy: .public)")
            return false
        }
        // Released while we were looking it up.
        guard !pokemon.isDeleted, pokemon.modelContext != nil else { return false }
        pokemon.pokemonID = resolved.pokemonID
        pokemon.speciesID = resolved.speciesID
        pokemon.name = resolved.name
        pokemon.spriteLocalPath = resolved.spriteLocalPath
        pokemon.typesRaw = resolved.types.joined(separator: ",")
        pokemon.currentEvolutionStage += 1
        if let chainID = resolved.evolutionChainID { pokemon.evolutionChainID = chainID }
        try? context.save()
        Log.pokemon.info("evolved into \(resolved.name, privacy: .public)")
        return true
    }
}
