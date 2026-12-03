//
//  PokemonRepository.swift
//  PokeNotch
//
//  Bridges the PokéAPI + SpriteCache into ready-to-persist data. Network and disk
//  work happen off the main actor; callers hop to @MainActor to write SwiftData.
//

import Foundation

/// A fully resolved Pokémon (static facts + a local sprite path) ready to become
/// an OwnedPokemon or PendingEncounter.
nonisolated struct ResolvedPokemon: Sendable, Equatable {
    let pokemonID: Int
    let speciesID: Int
    let name: String
    let types: [String]
    let evolutionChainID: Int?
    let isShiny: Bool
    /// PokéAPI capture rate 0–255 (drives the catch chance).
    let captureRate: Int
    /// Local sprite path (nil -> caller shows a placeholder).
    let spriteLocalPath: String?
    let spriteRemoteURL: String?
}

actor PokemonRepository {
    let api: PokeAPIClient
    let sprites: SpriteCache

    init(api: PokeAPIClient = PokeAPIClient(), sprites: SpriteCache = SpriteCache()) {
        self.api = api
        self.sprites = sprites
    }

    /// Resolves a Pokémon by id or name: fetches the Pokémon + species, then caches
    /// the appropriate (normal/shiny) sprite. Species lookup failures are tolerated
    /// (we still return the Pokémon with best-effort species data).
    func resolve(idOrName: String, shiny: Bool = false) async throws -> ResolvedPokemon {
        let pokemon = try await api.pokemon(idOrName)

        var speciesID = pokemon.species.id ?? pokemon.id
        var evolutionChainID: Int?
        // Species slug, not the pokemon's ("vulpix", not "vulpix-alola"): the
        // regional prefix is added below.
        var displayName = pokemon.species.name.capitalized
        var captureRate = CaptureService.defaultCaptureRate

        if let species = try? await api.species(String(speciesID)) {
            speciesID = species.id
            evolutionChainID = species.evolutionChain?.id
            displayName = species.localizedName(language: "en")
            captureRate = species.captureRate ?? CaptureService.defaultCaptureRate
        }
        // Regional forms keep the species name with their region ("Alolan Vulpix").
        displayName = RegionalForms.displayName(speciesName: displayName, formName: pokemon.name)
        // Forms a Key Item gives have their own name ("Black Kyurem").
        if let form = ItemForms.form(pokemonID: pokemon.id) { displayName = form.name }

        let remote = shiny ? pokemon.sprites.frontShiny : pokemon.sprites.frontDefault
        let fallbackRemote = remote ?? pokemon.sprites.frontDefault
        let localPath = await sprites.localSpritePath(
            pokemonID: pokemon.id,
            remoteURL: fallbackRemote,
            shiny: shiny
        )

        return ResolvedPokemon(
            pokemonID: pokemon.id,
            speciesID: speciesID,
            name: displayName,
            types: pokemon.typeNames,
            evolutionChainID: evolutionChainID,
            isShiny: shiny,
            captureRate: captureRate,
            spriteLocalPath: localPath,
            spriteRemoteURL: fallbackRemote
        )
    }

    /// Real height in decimeters (PokéAPI; nil when offline and not cached).
    func height(pokemonID: Int) async -> Int? {
        try? await api.pokemon(id: pokemonID).height
    }

    /// Base stats for a Pokémon form (nil when offline and not cached).
    func baseStats(pokemonID: Int) async -> BaseStats? {
        guard let dto = try? await api.pokemonStats(id: pokemonID) else { return nil }
        return BaseStats(hp: dto.value("hp"), attack: dto.value("attack"), defense: dto.value("defense"),
                         spAttack: dto.value("special-attack"), spDefense: dto.value("special-defense"),
                         speed: dto.value("speed"))
    }

    /// Level-up learnset (only moves the battle catalog knows). Nil offline.
    func learnset(pokemonID: Int) async -> [LearnEntry]? {
        guard let dto = try? await api.pokemonBattle(id: pokemonID) else { return nil }
        let learned = dto.levelUpMoves
            .filter { MoveCatalog.move($0.name) != nil }
            .map { LearnEntry(move: $0.name, level: $0.level) }
        // Moves that come with a form (Heat Rotom's Overheat).
        return learned + (FormMoves.gained[pokemonID] ?? []).map { LearnEntry(move: $0, level: 1) }
    }

    /// Gym Leaders' moves this Pokémon can learn in the games. Nil offline.
    func teachableLeaderMoves(pokemonID: Int) async -> [String]? {
        guard let dto = try? await api.pokemonBattle(id: pokemonID) else { return nil }
        return dto.teachableMoves.filter(LeaderMoves.all.contains).sorted()
    }

    /// Resolves the full evolution graph for a species (used by EvolutionService).
    func evolutionGraph(forSpecies idOrName: String) async throws -> EvolutionGraph {
        let chain = try await api.evolutionChain(forSpecies: idOrName)
        return EvolutionGraph(chain: chain)
    }
}
