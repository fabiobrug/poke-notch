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

@MainActor
final class EvolutionService {
    private let repository: PokemonRepository
    private let resolver: EvolutionRuleResolver

    init(repository: PokemonRepository, resolver: EvolutionRuleResolver = EvolutionRuleResolver()) {
        self.repository = repository
        self.resolver = resolver
    }

    /// All next-step evolutions for a species (branching supported), with resolved
    /// PokeNotch level requirements. Empty for final forms or on network failure.
    func candidates(speciesID: Int, speciesName: String = "") async -> [EvolutionCandidate] {
        // Look up the chain by species id (robust to display-name quirks).
        guard let graph = try? await repository.evolutionGraph(forSpecies: String(speciesID)) else {
            return []
        }
        let options = graph.options(fromSpeciesID: speciesID)
        return options.map { option in
            let rule = resolver.resolve(option)
            return EvolutionCandidate(
                toSpeciesID: option.toSpeciesID ?? -1,
                toSpeciesName: option.toSpeciesName,
                requiredLevel: rule.requiredLevel,
                originalTrigger: rule.originalTrigger,
                wasConverted: rule.wasConverted,
                minAffection: rule.minAffection,
                timeOfDay: rule.timeOfDay
            )
        }
        .filter { $0.toSpeciesID > 0 }
    }

    /// Candidates the Pokémon currently qualifies for (level, friendship, time of day).
    func eligibleCandidates(for pokemon: OwnedPokemon, affection: Int = BondRules.maxAffection,
                            now: Date = Date()) async -> [EvolutionCandidate] {
        let all = await candidates(speciesID: pokemon.speciesID)
        let time = TimeOfDay.at(now)
        return all.filter {
            EvolutionRuleResolver.qualifies($0.rule, level: pokemon.level, affection: affection, timeOfDay: time)
        }
    }

    /// Performs the evolution into `candidate`: resolves the new form, caches its
    /// sprite, and updates the OwnedPokemon in place (keeping level/XP/identity).
    @discardableResult
    func evolve(_ pokemon: OwnedPokemon, to candidate: EvolutionCandidate, in context: ModelContext) async -> Bool {
        guard let resolved = try? await repository.resolve(idOrName: String(candidate.toSpeciesID), shiny: pokemon.isShiny) else {
            Log.pokemon.error("evolution resolve failed for species \(candidate.toSpeciesID)")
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
