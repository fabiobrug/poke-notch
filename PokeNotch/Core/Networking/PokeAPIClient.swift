//
//  PokeAPIClient.swift
//  PokeNotch
//
//  Typed async client for https://pokeapi.co/api/v2/. Reads from the on-disk TTL
//  cache first, then the network, then writes back. The transport is injectable so
//  tests never hit the real PokéAPI.
//

import Foundation
import os

/// Minimal transport seam so tests can stub network responses.
nonisolated protocol PokeAPITransport: Sendable {
    func data(from url: URL) async throws -> Data
}

extension NetworkClient: PokeAPITransport {}

actor PokeAPIClient {
    static let baseURL = URL(string: "https://pokeapi.co/api/v2/")!

    private let transport: PokeAPITransport
    private let cache: PokeAPICache
    private let decoder = JSONDecoder()

    init(transport: PokeAPITransport = NetworkClient(), cache: PokeAPICache = PokeAPICache()) {
        self.transport = transport
        self.cache = cache
    }

    // MARK: - Endpoints

    func pokemon(_ idOrName: String) async throws -> PokemonDTO {
        try await fetch("pokemon/\(normalized(idOrName))", as: PokemonDTO.self, ttl: PokeAPICache.TTL.pokemon)
    }

    func pokemon(id: Int) async throws -> PokemonDTO {
        try await pokemon(String(id))
    }

    func pokemonStats(id: Int) async throws -> PokemonStatsDTO {
        try await fetch("pokemon/\(id)", cacheKey: "pokemon-stats/\(id)", as: PokemonStatsDTO.self, ttl: PokeAPICache.TTL.pokemon)
    }

    func pokemonBattle(id: Int) async throws -> PokemonBattleDTO {
        try await fetch("pokemon/\(id)", cacheKey: "pokemon-battle-v2/\(id)", as: PokemonBattleDTO.self, ttl: PokeAPICache.TTL.pokemon)
    }

    func pokemonCries(id: Int) async throws -> PokemonCriesDTO {
        try await fetch("pokemon/\(id)", cacheKey: "pokemon-cries/\(id)", as: PokemonCriesDTO.self, ttl: PokeAPICache.TTL.species)
    }

    func speciesDetails(id: Int) async throws -> PokemonSpeciesDetailsDTO {
        try await fetch("pokemon-species/\(id)", cacheKey: "species-details/\(id)", as: PokemonSpeciesDetailsDTO.self,
                        ttl: PokeAPICache.TTL.species)
    }

    func type(_ name: String) async throws -> PokemonTypeDTO {
        try await fetch("type/\(normalized(name))", as: PokemonTypeDTO.self, ttl: PokeAPICache.TTL.species)
    }

    func itemCategory(_ name: String) async throws -> ItemCategoryDTO {
        try await fetch("item-category/\(normalized(name))", as: ItemCategoryDTO.self, ttl: PokeAPICache.TTL.species)
    }

    func pokemonFormData(_ name: String) async throws -> PokemonFormDataDTO {
        try await fetch("pokemon/\(normalized(name))", cacheKey: "pokemon-form-data/\(normalized(name))",
                        as: PokemonFormDataDTO.self, ttl: PokeAPICache.TTL.species)
    }

    func species(_ idOrName: String) async throws -> PokemonSpeciesDTO {
        try await fetch("pokemon-species/\(normalized(idOrName))", as: PokemonSpeciesDTO.self, ttl: PokeAPICache.TTL.species)
    }

    func species(id: Int) async throws -> PokemonSpeciesDTO {
        try await species(String(id))
    }

    func evolutionChain(id: Int) async throws -> EvolutionChainDTO {
        // v3 key: entries cached before regional-form support (v2) lack the
        // required/evolved form fields; v2 added friendship and time of day.
        do {
            return try await fetch("evolution-chain/\(id)", cacheKey: "evolution-chain-v3/\(id)",
                                   as: EvolutionChainDTO.self, ttl: PokeAPICache.TTL.evolution)
        } catch {
            // Offline: an older v2 entry still evolves default forms correctly
            // (regional forms simply find no path until it's refreshed).
            if let stale = await cache.value(EvolutionChainDTO.self, key: "evolution-chain-v2/\(id)",
                                             ttl: .infinity) {
                return stale
            }
            throw error
        }
    }

    /// Convenience: resolve a Pokémon's full evolution chain in one call.
    func evolutionChain(forSpecies idOrName: String) async throws -> EvolutionChainDTO {
        let species = try await species(idOrName)
        guard let chainID = species.evolutionChain?.id else {
            throw NetworkError.decoding("Species \(idOrName) has no evolution chain id")
        }
        return try await evolutionChain(id: chainID)
    }

    /// Page of the base Pokédex list (used to build the encounter pool).
    func pokemonList(limit: Int, offset: Int) async throws -> APIResourceList {
        let path = "pokemon?limit=\(limit)&offset=\(offset)"
        // The list endpoint uses a query string, so build the URL directly.
        return try await fetch(path, as: APIResourceList.self, ttl: PokeAPICache.TTL.list)
    }

    // MARK: - Core fetch (cache → network → cache)

    private func fetch<T: Codable & Sendable>(_ path: String, cacheKey: String? = nil, as type: T.Type, ttl: TimeInterval) async throws -> T {
        let key = cacheKey ?? path
        if let cached = await cache.value(T.self, key: key, ttl: ttl) {
            Log.pokeapi.debug("cache hit \(path, privacy: .public)")
            return cached
        }
        guard let url = URL(string: path, relativeTo: Self.baseURL) else {
            throw NetworkError.invalidURL(path)
        }
        Log.pokeapi.debug("fetch \(url.absoluteString, privacy: .public)")
        let data = try await transport.data(from: url)
        let value: T
        do {
            value = try decoder.decode(T.self, from: data)
        } catch {
            throw NetworkError.decoding("\(T.self): \(error)")
        }
        await cache.store(value, key: key)
        return value
    }

    private func normalized(_ idOrName: String) -> String {
        idOrName.trimmingCharacters(in: .whitespaces).lowercased()
    }
}
