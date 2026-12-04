//
//  HiddenForms.swift
//  PokeNotch
//
//  Looks the games decide by something PokeNotch doesn't keep, like a nature.
//  Each Pokémon gets its own fixed roll instead (the same stable roll as the
//  regional chance, so it never changes between launches), and about as many
//  come out each way as in the games. Wild ones roll when they appear.
//

import Foundation

nonisolated enum HiddenForms {
    struct Form: Sendable, Equatable {
        /// The species that has this look.
        let speciesID: Int
        /// The PokéAPI variety ("toxtricity-low-key").
        let name: String
        /// How often it comes out this way.
        let chance: Double
    }

    /// Low Key Toxtricity (blue) comes from 12 of the 25 natures; the other 13
    /// give Amped (yellow), the PokéAPI's default.
    static let all: [Form] = [
        Form(speciesID: 849, name: "toxtricity-low-key", chance: 12.0 / 25.0),
    ]

    /// The look `pokemon` takes when it evolves into `speciesID` (nil = the usual
    /// one). Fixed per Pokémon, like a nature.
    static func form(for pokemon: UUID, becoming speciesID: Int) -> String? {
        all.first { $0.speciesID == speciesID && RegionalForms.roll(id: pokemon, salt: $0.name) < $0.chance }?.name
    }

    /// A wild `speciesID`'s look from a [0, 1) roll (nil = the usual one).
    static func wildForm(speciesID: Int, roll: Double) -> String? {
        all.first { $0.speciesID == speciesID && roll < $0.chance }?.name
    }

    /// Whether `name` is one of these looks for `speciesID`.
    static func isForm(_ name: String, of speciesID: Int) -> Bool {
        all.contains { $0.speciesID == speciesID && $0.name == name }
    }
}
