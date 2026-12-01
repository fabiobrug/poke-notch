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

/// An evolution the player put off with "Later", tied to the Pokémon it was for.
nonisolated struct DeferredEvolution: Sendable, Equatable {
    let pokemonID: UUID
    let candidate: EvolutionCandidate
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
    /// does so by its own fixed roll, so the prompt already shows what it becomes.
    func candidates(for pokemon: OwnedPokemon) async -> [EvolutionCandidate] {
        guard RegionalForms.isAlternateForm(pokemonID: pokemon.pokemonID) else {
            return await candidates(speciesID: pokemon.speciesID).map { candidate in
                guard let regional = candidate.regionalFormName, candidate.toFormName == nil,
                      RegionalForms.evolvesRegionally(pokemon: pokemon.uuid, into: regional) else { return candidate }
                var c = candidate
                c.toFormName = regional
                return c
            }
        }
        guard let form = await repository.formName(pokemonID: pokemon.pokemonID, speciesID: pokemon.speciesID) else {
            return []
        }
        return await candidates(speciesID: pokemon.speciesID, form: form)
    }

    /// Candidates the Pokémon currently qualifies for (level, friendship, time of day).
    func eligibleCandidates(for pokemon: OwnedPokemon, affection: Int = BondRules.maxAffection,
                            now: Date = Date()) async -> [EvolutionCandidate] {
        let all = await candidates(for: pokemon)
        let time = TimeOfDay.at(now)
        return all.filter {
            EvolutionRuleResolver.qualifies($0.rule, level: pokemon.level, affection: affection, timeOfDay: time)
        }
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
