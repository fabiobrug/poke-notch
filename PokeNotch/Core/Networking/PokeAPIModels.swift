//
//  PokeAPIModels.swift
//  PokeNotch
//
//  Codable models for the subset of https://pokeapi.co/api/v2/ that PokeNotch uses.
//  Docs: https://pokeapi.co/docs/v2 — only public Pokémon data is requested.
//  Marked `nonisolated` so decoding runs off the main actor cleanly under the
//  project's default-MainActor isolation.
//

import Foundation

// MARK: - Shared

nonisolated struct NamedAPIResource: Codable, Hashable, Sendable {
    let name: String
    let url: String

    /// Trailing path id, e.g. ".../pokemon-species/25/" -> 25. Nil for list-style URLs.
    var id: Int? { Self.trailingID(from: url) }

    static func trailingID(from url: String) -> Int? {
        let trimmed = url.split(separator: "/").last.map(String.init)
        return trimmed.flatMap(Int.init)
    }
}

nonisolated struct APIResourceList: Codable, Sendable {
    let count: Int
    let next: String?
    let previous: String?
    let results: [NamedAPIResource]
}

// MARK: - /pokemon/{id-or-name}/

nonisolated struct PokemonDTO: Codable, Sendable {
    let id: Int
    let name: String
    let baseExperience: Int?
    let height: Int?
    let weight: Int?
    let sprites: Sprites
    let types: [TypeSlot]
    let species: NamedAPIResource

    enum CodingKeys: String, CodingKey {
        case id, name, height, weight, sprites, types, species
        case baseExperience = "base_experience"
    }

    nonisolated struct TypeSlot: Codable, Sendable {
        let slot: Int
        let type: NamedAPIResource
    }

    nonisolated struct Sprites: Codable, Sendable {
        let frontDefault: String?
        let frontShiny: String?

        enum CodingKeys: String, CodingKey {
            case frontDefault = "front_default"
            case frontShiny = "front_shiny"
        }
    }

    var typeNames: [String] { types.sorted { $0.slot < $1.slot }.map { $0.type.name } }
}

/// Just the base stats of `/pokemon/{id}/` — cached under its own key because the
/// full PokemonDTO cache predates stats.
nonisolated struct PokemonStatsDTO: Codable, Sendable {
    let id: Int
    let stats: [StatSlot]

    nonisolated struct StatSlot: Codable, Sendable {
        let baseStat: Int
        let stat: NamedAPIResource

        enum CodingKeys: String, CodingKey {
            case baseStat = "base_stat"
            case stat
        }
    }

    func value(_ name: String) -> Int { stats.first { $0.stat.name == name }?.baseStat ?? 70 }
}

/// Stats + level-up learnset of `/pokemon/{id}/`, for battles (own cache key).
nonisolated struct PokemonBattleDTO: Codable, Sendable {
    let id: Int
    let stats: [PokemonStatsDTO.StatSlot]
    let moves: [MoveSlot]

    nonisolated struct MoveSlot: Codable, Sendable {
        let move: NamedAPIResource
        let versionGroupDetails: [Detail]

        enum CodingKeys: String, CodingKey {
            case move
            case versionGroupDetails = "version_group_details"
        }

        nonisolated struct Detail: Codable, Sendable {
            let levelLearnedAt: Int
            let moveLearnMethod: NamedAPIResource
            let versionGroup: NamedAPIResource

            enum CodingKeys: String, CodingKey {
                case levelLearnedAt = "level_learned_at"
                case moveLearnMethod = "move_learn_method"
                case versionGroup = "version_group"
            }
        }
    }

    /// Newest games first — the learnset is read from the most recent one that
    /// has this Pokémon (older games disagree on levels).
    static let versionGroupPreference = [
        "scarlet-violet", "legends-arceus", "brilliant-diamond-and-shining-pearl", "sword-shield",
        "lets-go-pikachu-lets-go-eevee", "ultra-sun-ultra-moon", "sun-moon", "omega-ruby-alpha-sapphire",
        "x-y", "black-2-white-2", "black-white", "heartgold-soulsilver", "platinum", "diamond-pearl",
        "firered-leafgreen", "emerald", "ruby-sapphire", "crystal", "gold-silver", "yellow", "red-blue",
    ]

    /// Level-up moves (level 0 = learned on evolution → 1) from the newest game.
    var levelUpMoves: [(name: String, level: Int)] {
        let levelUp = moves.flatMap { slot in
            slot.versionGroupDetails
                .filter { $0.moveLearnMethod.name == "level-up" }
                .map { (move: slot.move.name, group: $0.versionGroup.name, level: $0.levelLearnedAt) }
        }
        let groups = Set(levelUp.map(\.group))
        guard let group = Self.versionGroupPreference.first(where: groups.contains) ?? groups.first else { return [] }
        var seen = Set<String>()
        return levelUp.filter { $0.group == group && seen.insert($0.move).inserted }
            .map { ($0.move, max(1, $0.level)) }
    }
}

// MARK: - /pokemon-species/{id-or-name}/

nonisolated struct PokemonSpeciesDTO: Codable, Sendable {
    let id: Int
    let name: String
    let isLegendary: Bool
    let isMythical: Bool
    let isBaby: Bool
    /// PokéAPI capture rate 0–255 (drives the catch chance).
    let captureRate: Int?
    let generation: NamedAPIResource
    let evolutionChain: EvolutionChainRef?
    let evolvesFromSpecies: NamedAPIResource?
    let names: [Name]

    enum CodingKeys: String, CodingKey {
        case id, name, generation, names
        case isLegendary = "is_legendary"
        case isMythical = "is_mythical"
        case isBaby = "is_baby"
        case captureRate = "capture_rate"
        case evolutionChain = "evolution_chain"
        case evolvesFromSpecies = "evolves_from_species"
    }

    nonisolated struct EvolutionChainRef: Codable, Sendable {
        let url: String
        var id: Int? { NamedAPIResource.trailingID(from: url) }
    }

    nonisolated struct Name: Codable, Sendable {
        let name: String
        let language: NamedAPIResource
    }

    /// Localized display name for a language code (e.g. "en"), falling back to the API slug.
    func localizedName(language code: String = "en") -> String {
        names.first { $0.language.name == code }?.name ?? name.capitalized
    }

    /// Generation number parsed from "generation-i" ... "generation-ix".
    var generationNumber: Int? { Self.romanGeneration[generation.name] }

    private static let romanGeneration: [String: Int] = [
        "generation-i": 1, "generation-ii": 2, "generation-iii": 3,
        "generation-iv": 4, "generation-v": 5, "generation-vi": 6,
        "generation-vii": 7, "generation-viii": 8, "generation-ix": 9,
    ]
}

// MARK: - /evolution-chain/{id}/

nonisolated struct EvolutionChainDTO: Codable, Sendable {
    let id: Int
    let chain: ChainLink

    nonisolated struct ChainLink: Codable, Sendable {
        let isBaby: Bool
        let species: NamedAPIResource
        let evolutionDetails: [EvolutionDetail]
        let evolvesTo: [ChainLink]

        enum CodingKeys: String, CodingKey {
            case species
            case isBaby = "is_baby"
            case evolutionDetails = "evolution_details"
            case evolvesTo = "evolves_to"
        }
    }

    /// One way a species can evolve. PokéAPI expresses many trigger types; PokeNotch
    /// only needs a simplified subset (see EvolutionRuleResolver, Phase 6).
    nonisolated struct EvolutionDetail: Codable, Sendable {
        let minLevel: Int?
        let minHappiness: Int?
        let trigger: NamedAPIResource?
        let item: NamedAPIResource?
        let heldItem: NamedAPIResource?
        let timeOfDay: String?
        let knownMove: NamedAPIResource?
        let gender: Int?

        enum CodingKeys: String, CodingKey {
            case trigger, item, gender
            case minLevel = "min_level"
            case minHappiness = "min_happiness"
            case heldItem = "held_item"
            case timeOfDay = "time_of_day"
            case knownMove = "known_move"
        }
    }
}
