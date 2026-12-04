//
//  EncounterFlavor.swift
//  PokeNotch
//
//  What makes a wild encounter feel like it belongs to the moment:
//   • the calendar's events (festivals, swarms, Community Days… see EventCalendar),
//     with featured species and better shiny odds;
//   • the night — Ghost and Dark types come out after dark;
//   • the habitat of your work — a commit in a Rust repo turns up Steel types;
//   • an active Mega Evolution draws Pokémon of its own types.
//  Pure value logic — unit tested.
//

import Foundation

// MARK: - Habitat by language

nonisolated enum LanguageHabitat {
    /// GitHub's primary language of a repo → the types that live there.
    static let map: [String: [String]] = [
        "swift": ["flying", "normal"],          // swift birds
        "objective-c": ["normal", "flying"],
        "rust": ["steel"],
        "go": ["ground"],                       // the gopher digs
        "python": ["poison", "grass"],          // snakes in the grass
        "javascript": ["electric"],
        "typescript": ["electric", "psychic"],
        "java": ["fire"],                       // hot coffee
        "kotlin": ["psychic"],
        "c": ["fighting"],
        "c++": ["fighting", "steel"],
        "c#": ["psychic", "steel"],
        "ruby": ["rock", "fairy"],              // gems
        "php": ["ground", "normal"],            // the elephant
        "shell": ["water"],                     // shellfish
        "dockerfile": ["water"],                // the whale
        "html": ["grass", "bug"],
        "css": ["fairy"],
        "scss": ["fairy"],
        "vue": ["grass"],
        "svelte": ["fire"],
        "dart": ["flying"],
        "elixir": ["psychic", "poison"],
        "haskell": ["psychic"],
        "lua": ["ghost", "fairy"],              // the moon
        "sql": ["ice"],
        "plpgsql": ["ice", "water"],
        "hcl": ["ground", "rock"],
        "nix": ["ice"],
        "zig": ["electric", "dragon"],
        "scala": ["rock"],
        "clojure": ["grass"],
        "r": ["normal"],
        "julia": ["psychic"],
        "jupyter notebook": ["psychic", "poison"],
        "assembly": ["rock", "steel"],
        "perl": ["water"],                      // pearls
        "markdown": ["normal"],
        "mdx": ["normal"],
    ]

    static func types(for language: String?) -> [String] {
        guard let language, !language.isEmpty else { return [] }
        return map[language.lowercased()] ?? []
    }
}

// MARK: - Choosing the flavour of one encounter

nonisolated struct EncounterContext: Sendable, Equatable {
    var timeOfDay: TimeOfDay = .day
    var events: [GameEvent] = []
    /// Types from the language of the repo you just committed to (commit encounters).
    var habitatTypes: [String] = []
    var habitatLabel: String?
    /// Types of an active Mega Evolution.
    var megaTypes: [String] = []

    static let neutral = EncounterContext()

    /// The context for an encounter at `level`: events fitted to it (see GameEvent.fitted).
    func fitted(level: Int, lastSpeciesID: Int = 1025) -> EncounterContext {
        var copy = self
        copy.events = events.compactMap { $0.fitted(level: level, lastSpeciesID: lastSpeciesID) }
        return copy
    }
}

nonisolated enum EncounterFlavor: Sendable, Equatable {
    case none
    case species(Int, note: String, shinyBoost: Int)
    case type(String, note: String)

    var note: String? {
        switch self {
        case .none: nil
        case .species(_, let note, _), .type(_, let note): note
        }
    }
}

nonisolated enum EncounterBias {
    /// The most that all of today's events together decide: the rest stays ordinary.
    static let eventCap = 0.55
    static let nightChance = 0.3
    static let habitatChance = 0.5
    static let megaChance = 0.25

    /// Decides the flavour of one wild encounter. `rolls` are independent [0,1) values.
    static func flavor(_ ctx: EncounterContext, roll: Double, pickRoll: Double) -> EncounterFlavor {
        var threshold = 0.0
        // Several events at once share `eventCap`, each in proportion to its own chance.
        let wanted = ctx.events.reduce(0) { $0 + $1.biasChance }
        let scale = wanted > eventCap ? eventCap / wanted : 1

        for event in ctx.events {
            let bias = event.biasChance * scale
            if !event.featuredSpecies.isEmpty {
                let share = event.boostedTypes.isEmpty ? bias : bias / 2
                threshold += share
                if roll < threshold {
                    let species = event.featuredSpecies[index(pickRoll, event.featuredSpecies.count)]
                    return .species(species, note: event.name, shinyBoost: event.shinyBoost)
                }
            }
            if !event.boostedTypes.isEmpty {
                threshold += event.featuredSpecies.isEmpty ? bias : bias / 2
                if roll < threshold {
                    return .type(event.boostedTypes[index(pickRoll, event.boostedTypes.count)], note: event.name)
                }
            }
        }
        if !ctx.megaTypes.isEmpty {
            threshold += megaChance
            if roll < threshold {
                return .type(ctx.megaTypes[index(pickRoll, ctx.megaTypes.count)], note: "Drawn by your Mega Evolution")
            }
        }
        if !ctx.habitatTypes.isEmpty {
            threshold += habitatChance
            if roll < threshold {
                let note = ctx.habitatLabel.map { "Found near your \($0) code" } ?? "Found near your code"
                return .type(ctx.habitatTypes[index(pickRoll, ctx.habitatTypes.count)], note: note)
            }
        }
        if ctx.timeOfDay.isNight {
            threshold += nightChance
            if roll < threshold {
                return .type(pickRoll < 0.5 ? "ghost" : "dark", note: "It came out in the dark")
            }
        }
        return .none
    }

    /// Picks a species of `type` from the PokéAPI list, limited to the encounter pool
    /// and to the species that can be met at `level` (rare lines less often). Nil
    /// when none fits: the encounter is an ordinary one then.
    static func pickSpecies(from typeSpecies: [Int], pool: PokemonPool, level: Int = 100, roll: Double) -> Int? {
        let allowed = Set(pool.allowed)
        return WildLevels.pick(from: typeSpecies.filter { allowed.contains($0) }, level: level, roll: roll)
    }

    private static func index(_ roll: Double, _ count: Int) -> Int {
        min(max(Int(roll * Double(count)), 0), max(0, count - 1))
    }
}
