//
//  PokeAPIClientTests.swift
//  PokeNotchTests
//

import Foundation
import Testing
@testable import PokeNotch

private func tempCacheDir() -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("PokeNotchTests-\(UUID().uuidString)", isDirectory: true)
    return dir
}

struct PokeAPIClientTests {
    @Test func decodesPokemon() async throws {
        let stub = StubTransport(["pokemon/bulbasaur": PokeAPIFixtures.bulbasaurPokemon])
        let client = PokeAPIClient(transport: stub, cache: PokeAPICache(directory: tempCacheDir()))

        let mon = try await client.pokemon("bulbasaur")
        #expect(mon.id == 1)
        #expect(mon.name == "bulbasaur")
        #expect(mon.baseExperience == 64)
        #expect(mon.typeNames == ["grass", "poison"])
        #expect(mon.sprites.frontDefault == "https://img/1.png")
        #expect(mon.species.id == 1)
    }

    @Test func decodesSpeciesLocalizedName() async throws {
        let stub = StubTransport(["pokemon-species/1": PokeAPIFixtures.bulbasaurSpecies])
        let client = PokeAPIClient(transport: stub, cache: PokeAPICache(directory: tempCacheDir()))

        let species = try await client.species(id: 1)
        #expect(species.evolutionChain?.id == 1)
        #expect(species.generationNumber == 1)
        #expect(species.localizedName(language: "fr") == "Bulbizarre")
        #expect(species.localizedName(language: "en") == "Bulbasaur")
        #expect(species.isLegendary == false)
    }

    @Test func cachesAndDoesNotRefetch() async throws {
        let stub = StubTransport(["pokemon/bulbasaur": PokeAPIFixtures.bulbasaurPokemon])
        let cache = PokeAPICache(directory: tempCacheDir())
        let client = PokeAPIClient(transport: stub, cache: cache)

        _ = try await client.pokemon("bulbasaur")
        _ = try await client.pokemon("bulbasaur")

        #expect(await stub.calls() == 1)
    }

    @Test func resolvesEvolutionChainForSpecies() async throws {
        let stub = StubTransport([
            "pokemon-species/bulbasaur": PokeAPIFixtures.bulbasaurSpecies,
            "evolution-chain/1": PokeAPIFixtures.bulbasaurChain,
        ])
        let client = PokeAPIClient(transport: stub, cache: PokeAPICache(directory: tempCacheDir()))

        let chain = try await client.evolutionChain(forSpecies: "bulbasaur")
        #expect(chain.id == 1)
        #expect(chain.chain.species.name == "bulbasaur")
    }

    @Test func propagatesHTTPErrors() async throws {
        let stub = StubTransport([:]) // 404 for everything
        let client = PokeAPIClient(transport: stub, cache: PokeAPICache(directory: tempCacheDir()))
        await #expect(throws: NetworkError.self) {
            _ = try await client.pokemon("missingno")
        }
    }
}

struct PokeAPICacheTests {
    @Test func honorsTTL() async {
        let cache = PokeAPICache(directory: tempCacheDir())
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        await cache.store([1, 2, 3], key: "nums", now: t0)

        let fresh = await cache.value([Int].self, key: "nums", ttl: 100, now: t0.addingTimeInterval(50))
        #expect(fresh == [1, 2, 3])

        let stale = await cache.value([Int].self, key: "nums", ttl: 100, now: t0.addingTimeInterval(200))
        #expect(stale == nil)
    }

    @Test func missingKeyReturnsNil() async {
        let cache = PokeAPICache(directory: tempCacheDir())
        let value = await cache.value([Int].self, key: "absent", ttl: 100)
        #expect(value == nil)
    }
}
