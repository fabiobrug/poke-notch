//
//  PokemonRepository+Extras.swift
//  PokeNotch
//
//  PokéAPI lookups for the newer features: type lists (encounter flavour),
//  species details (Day Care egg groups, egg cycles, Pokédex entries), evolution
//  chain roots (what hatches from an egg) and Mega forms + Mega Stones.
//  Everything goes through PokeAPIClient's on-disk cache.
//

import Foundation

/// Breeding facts for one species.
nonisolated struct SpeciesBreedInfo: Sendable, Equatable {
    let speciesID: Int
    let eggGroups: [String]
    let isLegendary: Bool
    /// Species at the root of the evolution chain (what an egg hatches into).
    let baseSpeciesID: Int
    /// Egg cycles of the BASE species (PokéAPI `hatch_counter`).
    let eggCycles: Int
}

/// A Pokédex entry (shown for seen/caught species).
nonisolated struct DexEntry: Sendable, Equatable {
    let speciesID: Int
    let name: String
    let genus: String?
    let flavorText: String?
    let types: [String]
    let heightMeters: Double?
    let weightKilograms: Double?
    let spritePath: String?
}

extension PokemonRepository {
    /// Default-form species of a type ("ghost" → [92, 93, …]). Nil offline.
    func typeSpecies(_ type: String) async -> [Int]? {
        try? await api.type(type).speciesIDs
    }

    func speciesDetails(_ speciesID: Int) async -> PokemonSpeciesDetailsDTO? {
        try? await api.speciesDetails(id: speciesID)
    }

    /// Root species of the chain (Pichu for Raichu's line). Falls back to itself.
    func chainRoot(speciesID: Int) async -> Int {
        guard let graph = try? await evolutionGraph(forSpecies: String(speciesID)) else { return speciesID }
        return graph.nodes.first(where: { $0.stage == 0 })?.speciesID ?? speciesID
    }

    func breedInfo(speciesID: Int) async -> SpeciesBreedInfo? {
        guard let details = await speciesDetails(speciesID) else { return nil }
        let root = await chainRoot(speciesID: speciesID)
        let rootDetails = root == speciesID ? details : await speciesDetails(root)
        return SpeciesBreedInfo(
            speciesID: speciesID,
            eggGroups: details.eggGroupNames,
            isLegendary: details.isLegendary || details.isMythical,
            baseSpeciesID: root,
            eggCycles: rootDetails?.hatchCounter ?? details.hatchCounter ?? 20)
    }

    /// The species' Pokédex entry (genus, flavour text, size). Nil offline.
    func dexEntry(speciesID: Int) async -> DexEntry? {
        guard let details = await speciesDetails(speciesID) else { return nil }
        let pokemon = try? await api.pokemon(id: speciesID)
        let sprite = await sprites.localSpritePath(pokemonID: speciesID, remoteURL: pokemon?.sprites.frontDefault, shiny: false)
        return DexEntry(
            speciesID: speciesID,
            name: details.localizedName(),
            genus: details.genus,
            flavorText: details.latestFlavorText,
            types: pokemon?.typeNames ?? [],
            heightMeters: pokemon?.height.map { Double($0) / 10 },
            weightKilograms: pokemon?.weight.map { Double($0) / 10 },
            spritePath: sprite)
    }

    /// A species' normal sprite on disk (downloads once). Nil offline.
    func speciesSpritePath(_ speciesID: Int) async -> String? {
        if await sprites.isCached(pokemonID: speciesID, shiny: false) {
            return AppPaths.spritesNormal.appendingPathComponent("\(speciesID).png").path
        }
        let pokemon = try? await api.pokemon(id: speciesID)
        return await sprites.localSpritePath(pokemonID: speciesID, remoteURL: pokemon?.sprites.frontDefault, shiny: false)
    }

    /// Every Mega Stone PokéAPI knows (item slugs). Nil offline.
    func megaStoneSlugs() async -> [String]? {
        try? await api.itemCategory("mega-stones").items.map(\.name)
    }

    /// The Mega / Primal forms of a species, with types, stats and sprites.
    /// Empty when it has none; nil when offline.
    func megaForms(speciesID: Int, displayName: String) async -> [MegaForm]? {
        guard let details = await speciesDetails(speciesID) else { return nil }
        let varieties = details.megaVarieties
        guard !varieties.isEmpty else { return [] }
        let stones = await megaStoneSlugs() ?? []
        var forms: [MegaForm] = []
        for variety in varieties {
            guard let data = try? await api.pokemonFormData(variety.name) else { continue }
            let normal = await sprites.localSpritePath(pokemonID: data.id, remoteURL: data.sprites.frontDefault, shiny: false)
            let shiny = await sprites.localSpritePath(pokemonID: data.id, remoteURL: data.sprites.frontShiny, shiny: true)
            let stone = MegaRules.stone(forForm: variety.name, speciesSlug: details.name, stoneSlugs: stones)
            forms.append(MegaForm(
                formName: variety.name, pokemonID: data.id,
                displayName: MegaRules.displayName(form: variety.name, speciesSlug: details.name, speciesName: displayName),
                types: data.typeNames,
                stats: BaseStats(hp: data.stat("hp"), attack: data.stat("attack"), defense: data.stat("defense"),
                                 spAttack: data.stat("special-attack"), spDefense: data.stat("special-defense"),
                                 speed: data.stat("speed")),
                spritePath: normal, shinySpritePath: shiny,
                stoneName: stone.name, stoneSlug: stone.slug))
        }
        return forms
    }
}
