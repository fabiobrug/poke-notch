//
//  PokeAPIFixtures.swift
//  PokeNotchTests
//
//  Inline JSON fixtures + a stubbed transport. Tests never hit the real PokéAPI.
//

import Foundation
@testable import PokeNotch

/// Records calls and serves canned JSON keyed by a URL substring.
actor StubTransport: PokeAPITransport {
    private let responses: [(String, Data)]
    private(set) var callCount = 0

    init(_ responses: [String: String]) {
        self.responses = responses.map { ($0, Data($1.utf8)) }
    }

    func data(from url: URL) async throws -> Data {
        callCount += 1
        let s = url.absoluteString
        for (key, data) in responses where s.contains(key) { return data }
        throw NetworkError.http(status: 404)
    }

    func calls() -> Int { callCount }
}

enum PokeAPIFixtures {
    static let bulbasaurPokemon = """
    {"id":1,"name":"bulbasaur","base_experience":64,"height":7,"weight":69,
     "sprites":{"front_default":"https://img/1.png","front_shiny":"https://img/shiny/1.png"},
     "types":[{"slot":1,"type":{"name":"grass","url":"https://pokeapi.co/api/v2/type/12/"}},
              {"slot":2,"type":{"name":"poison","url":"https://pokeapi.co/api/v2/type/4/"}}],
     "species":{"name":"bulbasaur","url":"https://pokeapi.co/api/v2/pokemon-species/1/"}}
    """

    static let bulbasaurSpecies = """
    {"id":1,"name":"bulbasaur","is_legendary":false,"is_mythical":false,"is_baby":false,
     "generation":{"name":"generation-i","url":"https://pokeapi.co/api/v2/generation/1/"},
     "evolution_chain":{"url":"https://pokeapi.co/api/v2/evolution-chain/1/"},
     "evolves_from_species":null,
     "names":[{"name":"Bulbasaur","language":{"name":"en","url":""}},
              {"name":"Bulbizarre","language":{"name":"fr","url":""}}]}
    """

    /// Linear: bulbasaur -> ivysaur (Lv16) -> venusaur (Lv32).
    static let bulbasaurChain = """
    {"id":1,"chain":{"is_baby":false,
      "species":{"name":"bulbasaur","url":"https://pokeapi.co/api/v2/pokemon-species/1/"},
      "evolution_details":[],
      "evolves_to":[{"is_baby":false,
        "species":{"name":"ivysaur","url":"https://pokeapi.co/api/v2/pokemon-species/2/"},
        "evolution_details":[{"min_level":16,"trigger":{"name":"level-up","url":""},"item":null}],
        "evolves_to":[{"is_baby":false,
          "species":{"name":"venusaur","url":"https://pokeapi.co/api/v2/pokemon-species/3/"},
          "evolution_details":[{"min_level":32,"trigger":{"name":"level-up","url":""},"item":null}],
          "evolves_to":[]}]}]}}
    """

    /// Branching: eevee -> {vaporeon, jolteon, flareon} via stones.
    static let eeveeChain = """
    {"id":67,"chain":{"is_baby":false,
      "species":{"name":"eevee","url":"https://pokeapi.co/api/v2/pokemon-species/133/"},
      "evolution_details":[],
      "evolves_to":[
        {"is_baby":false,"species":{"name":"vaporeon","url":"https://pokeapi.co/api/v2/pokemon-species/134/"},
         "evolution_details":[{"trigger":{"name":"use-item","url":""},"item":{"name":"water-stone","url":""}}],"evolves_to":[]},
        {"is_baby":false,"species":{"name":"jolteon","url":"https://pokeapi.co/api/v2/pokemon-species/135/"},
         "evolution_details":[{"trigger":{"name":"use-item","url":""},"item":{"name":"thunder-stone","url":""}}],"evolves_to":[]},
        {"is_baby":false,"species":{"name":"flareon","url":"https://pokeapi.co/api/v2/pokemon-species/136/"},
         "evolution_details":[{"trigger":{"name":"use-item","url":""},"item":{"name":"fire-stone","url":""}}],"evolves_to":[]}
      ]}}
    """

    /// No evolution: single node.
    static let taurosChain = """
    {"id":214,"chain":{"is_baby":false,
      "species":{"name":"tauros","url":"https://pokeapi.co/api/v2/pokemon-species/128/"},
      "evolution_details":[],"evolves_to":[]}}
    """
}
