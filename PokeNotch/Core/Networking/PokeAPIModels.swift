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

    /// Ways to learn a move in the main games (the rest are side games' or one-off gifts).
    static let teachingMethods: Set<String> = ["level-up", "machine", "tutor", "egg"]

    /// Every move it can learn in some main game, by level, TM, tutor or as an egg.
    var teachableMoves: [String] {
        moves.filter { slot in
            slot.versionGroupDetails.contains { Self.teachingMethods.contains($0.moveLearnMethod.name) }
        }
        .map(\.move.name)
    }
}

/// Slug + cry URLs of `/pokemon/{id}/` (own cache key).
nonisolated struct PokemonCriesDTO: Codable, Sendable {
    let id: Int
    let name: String
    let species: NamedAPIResource
    let cries: Cries?

    nonisolated struct Cries: Codable, Sendable {
        let latest: String?
        let legacy: String?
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

/// The extra species facts newer features need (Day Care, Pokédex entries, Mega
/// forms). Own cache key so the older `PokemonSpeciesDTO` cache stays valid.
nonisolated struct PokemonSpeciesDetailsDTO: Codable, Sendable {
    let id: Int
    let name: String
    let isLegendary: Bool
    let isMythical: Bool
    let isBaby: Bool
    let baseHappiness: Int?
    let hatchCounter: Int?
    let eggGroups: [NamedAPIResource]
    let genera: [Genus]
    let flavorTextEntries: [FlavorText]
    let varieties: [Variety]
    let evolutionChain: PokemonSpeciesDTO.EvolutionChainRef?
    let names: [PokemonSpeciesDTO.Name]

    enum CodingKeys: String, CodingKey {
        case id, name, genera, varieties, names
        case isLegendary = "is_legendary"
        case isMythical = "is_mythical"
        case isBaby = "is_baby"
        case baseHappiness = "base_happiness"
        case hatchCounter = "hatch_counter"
        case eggGroups = "egg_groups"
        case flavorTextEntries = "flavor_text_entries"
        case evolutionChain = "evolution_chain"
    }

    nonisolated struct Genus: Codable, Sendable {
        let genus: String
        let language: NamedAPIResource
    }

    nonisolated struct FlavorText: Codable, Sendable {
        let flavorText: String
        let language: NamedAPIResource
        let version: NamedAPIResource?

        enum CodingKeys: String, CodingKey {
            case language, version
            case flavorText = "flavor_text"
        }
    }

    nonisolated struct Variety: Codable, Sendable {
        let isDefault: Bool
        let pokemon: NamedAPIResource

        enum CodingKeys: String, CodingKey {
            case pokemon
            case isDefault = "is_default"
        }
    }

    func localizedName(language code: String = "en") -> String {
        names.first { $0.language.name == code }?.name ?? name.capitalized
    }

    /// "Seed Pokémon".
    var genus: String? { genera.first { $0.language.name == "en" }?.genus }

    /// The newest English Pokédex entry, cleaned of the games' line breaks.
    var latestFlavorText: String? {
        guard let entry = flavorTextEntries.last(where: { $0.language.name == "en" }) else { return nil }
        return entry.flavorText
            .replacingOccurrences(of: "\u{0C}", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\u{AD} ", with: "")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Regional varieties ("vulpix-alola", "meowth-galar") — see RegionalForms.
    var regionalVarieties: [String] { RegionalForms.regionalVarieties(varieties.map(\.pokemon.name)) }

    /// The slug of the variety with this pokemon id ("vulpix-alola" for 10103).
    func varietyName(pokemonID: Int) -> String? {
        varieties.first { $0.pokemon.id == pokemonID }?.pokemon.name
    }

    /// Mega / Primal varieties ("charizard-mega-x", "kyogre-primal").
    var megaVarieties: [NamedAPIResource] {
        varieties.map(\.pokemon).filter { $0.name.contains("-mega") || $0.name.hasSuffix("-primal") }
    }

    var eggGroupNames: [String] { eggGroups.map(\.name) }
}

/// `/type/{name}/` — every Pokémon of a type (encounter flavour: night, events,
/// language habitats).
nonisolated struct PokemonTypeDTO: Codable, Sendable {
    let name: String
    let pokemon: [Entry]

    nonisolated struct Entry: Codable, Sendable {
        let pokemon: NamedAPIResource
    }

    /// Default-form species ids (alt forms are ≥ 10000 and excluded).
    var speciesIDs: [Int] { pokemon.compactMap(\.pokemon.id).filter { $0 < 10_000 } }

    /// Every pokemon slug of this type, alternate forms included ("vulpix-alola"
    /// is Ice) — lets a type-themed encounter keep regional forms on theme.
    var pokemonNames: Set<String> { Set(pokemon.map(\.pokemon.name)) }
}

/// `/item-category/{name}/` — used to list every Mega Stone.
nonisolated struct ItemCategoryDTO: Codable, Sendable {
    let name: String
    let items: [NamedAPIResource]
}

/// Types, stats and sprites of `/pokemon/{name}/` for a Mega form (own cache key).
nonisolated struct PokemonFormDataDTO: Codable, Sendable {
    let id: Int
    let name: String
    let types: [PokemonDTO.TypeSlot]
    let stats: [PokemonStatsDTO.StatSlot]
    let sprites: PokemonDTO.Sprites

    var typeNames: [String] { types.sorted { $0.slot < $1.slot }.map { $0.type.name } }
    func stat(_ name: String) -> Int { stats.first { $0.stat.name == name }?.baseStat ?? 80 }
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
    nonisolated struct EvolutionDetail: Codable, Sendable, Hashable {
        let minLevel: Int?
        let minHappiness: Int?
        let trigger: NamedAPIResource?
        let item: NamedAPIResource?
        let heldItem: NamedAPIResource?
        let timeOfDay: String?
        let knownMove: NamedAPIResource?
        let gender: Int?
        let minAffection: Int?
        let knownMoveType: NamedAPIResource?
        /// Only this form evolves this way ("vulpix-alola" → Ice Stone). Regional
        /// lines and form-only evolutions (Galarian Meowth → Perrserker) use it.
        var requiredPokemonForm: NamedAPIResource? = nil
        /// The form it evolves into when not the default one ("ninetales-alola").
        var evolvedPokemonForm: NamedAPIResource? = nil
        /// Evolving in this region gives a regional form (Pikachu → Alolan Raichu
        /// in Alola). PokeNotch has no regions, so these paths are ignored.
        var region: NamedAPIResource? = nil

        enum CodingKeys: String, CodingKey {
            case trigger, item, gender, region
            case minLevel = "min_level"
            case minHappiness = "min_happiness"
            case minAffection = "min_affection"
            case knownMoveType = "known_move_type"
            case heldItem = "held_item"
            case timeOfDay = "time_of_day"
            case knownMove = "known_move"
            case requiredPokemonForm = "required_pokemon_form"
            case evolvedPokemonForm = "evolved_pokemon_form"
        }
    }
}
