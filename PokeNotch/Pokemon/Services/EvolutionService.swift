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
                wasConverted: rule.wasConverted
            )
        }
        .filter { $0.toSpeciesID > 0 }
    }

    /// Candidates the Pokémon currently qualifies for (level high enough).
    func eligibleCandidates(for pokemon: OwnedPokemon) async -> [EvolutionCandidate] {
        let all = await candidates(speciesID: pokemon.speciesID)
        return all.filter { pokemon.level >= $0.requiredLevel }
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
