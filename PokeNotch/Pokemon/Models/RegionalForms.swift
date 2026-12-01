//
//  RegionalForms.swift
//  PokeNotch
//
//  Regional forms — Alolan Vulpix, Galarian Meowth, Hisuian Growlithe, Paldean
//  Wooper… In the PokéAPI they are non-default VARIETIES of their species, with
//  their own pokemon id (≥ 10000), types, stats, moves and sprites, and a slug
//  that carries the region ("vulpix-alola", "darmanitan-galar-standard",
//  "tauros-paldea-blaze-breed").
//
//  How PokeNotch uses them:
//   • Encounters: when a species with regional varieties is drawn, the regional
//     form appears instead `spawnChance` of the time (one of them at random when
//     there are several — Meowth has Alolan and Galarian).
//   • Names: "Alolan Vulpix" — the species name with the region's adjective.
//   • Evolution: see EvolutionGraph — a regional form only follows the paths the
//     PokéAPI marks for it (`required_pokemon_form`), so Alolan Vulpix becomes
//     Alolan Ninetales, Galarian Meowth becomes Perrserker, and a normal Meowth
//     never turns into either.
//   • Evolving into a regional form: where the games give a regional form by
//     evolving in its region (Pikachu → Alolan Raichu, Exeggcute → Alolan
//     Exeggutor, Cubone → Alolan Marowak, Koffing → Galarian Weezing, Quilava →
//     Hisuian Typhlosion…), each Pokémon has `evolutionChance` of doing so —
//     rolled once from its own id, so asking again later never changes it.
//   • The Pokédex stays species-level: an Alolan Vulpix registers Vulpix.
//
//  Pure value logic — unit tested.
//

import Foundation

nonisolated enum RegionalForm: String, CaseIterable, Sendable {
    case alola, galar, hisui, paldea

    /// "Alolan", "Galarian", "Hisuian", "Paldean" — as the games write it.
    var adjective: String {
        switch self {
        case .alola: "Alolan"
        case .galar: "Galarian"
        case .hisui: "Hisuian"
        case .paldea: "Paldean"
        }
    }
}

nonisolated enum RegionalForms {
    /// Chance a species that has regional forms appears in one of them (40%):
    /// common enough to find, still a nice surprise.
    static let spawnChance = 0.4

    /// Chance a Pokémon evolves into the regional form its line can take
    /// (Pikachu → Alolan Raichu): the same 40%.
    static let evolutionChance = 0.4

    /// Whether this Pokémon evolves into `form` — fixed per Pokémon and form (a
    /// stable hash of both, not Swift's per-launch `hashValue`).
    static func evolvesRegionally(pokemon id: UUID, into form: String, chance: Double = evolutionChance) -> Bool {
        roll(id: id, salt: form) < chance
    }

    /// A stable number in [0, 1) for a Pokémon (FNV-1a over its id and `salt`).
    static func roll(id: UUID, salt: String) -> Double {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in Array((id.uuidString + "|" + salt).utf8) {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return Double(hash >> 11) / Double(UInt64(1) << 53)
    }

    /// Slug parts that mark a variety that is NOT a catchable regional form even
    /// when it names a region: totem Pokémon ("raticate-totem-alola"), Ash's
    /// Pikachu caps ("pikachu-alola-cap"), battle modes ("darmanitan-galar-zen")
    /// and temporary battle forms.
    static let excludedParts: Set<String> = ["totem", "cap", "zen", "gmax", "mega", "primal"]

    /// Every alternate form (regional or not) has a PokéAPI pokemon id ≥ 10000;
    /// default forms share their species' National Dex number.
    static let alternateFormMinID = 10_000

    static func isAlternateForm(pokemonID: Int) -> Bool { pokemonID >= alternateFormMinID }

    /// The region of a PokéAPI pokemon / pokemon-form slug, or nil for default
    /// forms and excluded varieties. "vulpix-alola" → .alola.
    static func region(ofForm name: String?) -> RegionalForm? {
        guard let name else { return nil }
        let parts = name.lowercased().split(separator: "-").map(String.init)
        guard parts.count > 1, excludedParts.isDisjoint(with: parts) else { return nil }
        // The first part is always the species ("mr-mime-galar" has two).
        return parts.dropFirst().lazy.compactMap(RegionalForm.init(rawValue:)).first
    }

    static func isRegional(_ name: String?) -> Bool { region(ofForm: name) != nil }

    /// The catchable regional forms among a species' varieties (slugs), in order.
    static func regionalVarieties(_ varieties: [String]) -> [String] {
        varieties.filter(isRegional)
    }

    /// The variety to spawn for a drawn species: one of its regional forms
    /// `chance` of the time, else nil (= the default form). `roll` decides
    /// whether, `pickRoll` which; both in [0, 1).
    static func spawnForm(varieties: [String], roll: Double, pickRoll: Double,
                          chance: Double = spawnChance) -> String? {
        let regional = regionalVarieties(varieties)
        guard !regional.isEmpty, roll < chance else { return nil }
        let index = min(max(Int(pickRoll * Double(regional.count)), 0), regional.count - 1)
        return regional[index]
    }

    /// "Alolan Vulpix" for ("Vulpix", "vulpix-alola"); the species name as-is for
    /// default forms. Never doubles the prefix.
    static func displayName(speciesName: String, formName: String?) -> String {
        guard let region = region(ofForm: formName) else { return speciesName }
        if speciesName.hasPrefix(region.adjective + " ") { return speciesName }
        return "\(region.adjective) \(speciesName)"
    }
}
