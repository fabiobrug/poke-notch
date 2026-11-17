//
//  EncounterFlavor.swift
//  PokeNotch
//
//  What makes a wild encounter feel like it belongs to the moment:
//   • seasonal events from the calendar (Halloween, Winter Festival, Valentine's)
//     and weekend Community Days with a featured species and boosted shiny odds;
//   • the night — Ghost and Dark types come out after dark;
//   • the habitat of your work — a commit in a Rust repo turns up Steel types;
//   • an active Mega Evolution draws Pokémon of its own types.
//  Pure value logic — unit tested.
//

import Foundation

// MARK: - Seasonal events

nonisolated struct GameEvent: Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    /// The line shown on the Partner screen, in the games' voice.
    let detail: String
    let icon: String
    let boostedTypes: [String]
    let featuredSpecies: [Int]
    /// Chance an encounter is drawn from this event (featured species / types).
    let biasChance: Double
    /// Shiny odds are divided by this for featured species.
    let shinyBoost: Int
}

nonisolated enum SeasonalEvents {
    /// Community Day species rotate by week: starters, Pikachu, Eevee and the
    /// pseudo-legendaries' first stages.
    static let communityDaySpecies = [
        147, 1, 4, 7, 25, 133, 246, 152, 155, 158, 371, 252, 255, 258, 374, 387, 390, 393, 443,
        495, 498, 501, 610, 633, 650, 653, 656, 704, 722, 725, 728, 782, 810, 813, 816, 885,
        906, 909, 912, 996,
    ]

    static let communityDayNames: [Int: String] = [
        147: "Dratini", 1: "Bulbasaur", 4: "Charmander", 7: "Squirtle", 25: "Pikachu", 133: "Eevee",
        246: "Larvitar", 152: "Chikorita", 155: "Cyndaquil", 158: "Totodile", 371: "Bagon", 252: "Treecko",
        255: "Torchic", 258: "Mudkip", 374: "Beldum", 387: "Turtwig", 390: "Chimchar", 393: "Piplup",
        443: "Gible", 495: "Snivy", 498: "Tepig", 501: "Oshawott", 610: "Axew", 633: "Deino",
        650: "Chespin", 653: "Fennekin", 656: "Froakie", 704: "Goomy", 722: "Rowlet", 725: "Litten",
        728: "Popplio", 782: "Jangmo-o", 810: "Grookey", 813: "Scorbunny", 816: "Sobble", 885: "Dreepy",
        906: "Sprigatito", 909: "Fuecoco", 912: "Quaxly", 996: "Frigibax",
    ]

    static func active(on date: Date, calendar: Calendar = .current) -> [GameEvent] {
        var events: [GameEvent] = []
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let year = calendar.component(.year, from: date)

        if (month == 10 && day >= 15) || (month == 11 && day == 1) {
            events.append(GameEvent(
                id: "halloween-\(year)", name: "Halloween",
                detail: "Something spooky is in the air… Ghost and Dark types are appearing more often!",
                icon: "moon.haze.fill", boostedTypes: ["ghost", "dark"],
                featuredSpecies: [92, 355, 425, 607, 708, 710, 854], biasChance: 0.35, shinyBoost: 2))
        }
        if month == 12 {
            events.append(GameEvent(
                id: "winter-\(year)", name: "Winter Festival",
                detail: "It's the Winter Festival! Ice types are everywhere, and Delibird is out delivering presents.",
                icon: "snowflake", boostedTypes: ["ice"],
                featuredSpecies: [225, 459, 613, 363, 582, 872, 215], biasChance: 0.35, shinyBoost: 4))
        }
        if month == 2, (7...14).contains(day) {
            events.append(GameEvent(
                id: "valentine-\(year)", name: "Lovely Week",
                detail: "Love is in the air! Fairy types and Luvdisc are appearing more often.",
                icon: "heart.fill", boostedTypes: ["fairy"],
                featuredSpecies: [370, 238, 682, 669, 173], biasChance: 0.3, shinyBoost: 2))
        }
        if let community = communityDay(on: date, calendar: calendar) {
            events.append(community)
        }
        return events
    }

    /// Saturdays and Sundays: one featured species, with much better shiny odds.
    static func communityDay(on date: Date, calendar: Calendar = .current) -> GameEvent? {
        guard let weekend = weekendIndex(of: date, calendar: calendar) else { return nil }
        let species = communityDaySpecies(on: date, calendar: calendar)
        return GameEvent(
            id: "community-\(weekend)", name: "Community Day",
            detail: "It's Community Day! A featured Pokémon is appearing everywhere — and shinies are far more common.",
            icon: "person.3.sequence.fill", boostedTypes: [],
            featuredSpecies: [species], biasChance: 0.3, shinyBoost: 8)
    }

    /// The weekend's featured species (the same on Saturday and Sunday).
    static func communityDaySpecies(on date: Date, calendar: Calendar = .current) -> Int {
        let weekend = weekendIndex(of: date, calendar: calendar) ?? 0
        return communityDaySpecies[((weekend % communityDaySpecies.count) + communityDaySpecies.count) % communityDaySpecies.count]
    }

    /// A number for the weekend `date` falls in, keyed by its Saturday (weeks roll
    /// over on Sunday in many calendars, so the week number can't be used). Nil on weekdays.
    static func weekendIndex(of date: Date, calendar: Calendar = .current) -> Int? {
        let weekday = calendar.component(.weekday, from: date) // 1 = Sunday, 7 = Saturday
        guard weekday == 1 || weekday == 7 else { return nil }
        let saturday = weekday == 1 ? calendar.date(byAdding: .day, value: -1, to: date) ?? date : date
        let days = Int((calendar.startOfDay(for: saturday).timeIntervalSinceReferenceDate / 86_400).rounded())
        return days / 7
    }
}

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
    static let nightChance = 0.3
    static let habitatChance = 0.5
    static let megaChance = 0.25

    /// Decides the flavour of one wild encounter. `rolls` are independent [0,1) values.
    static func flavor(_ ctx: EncounterContext, roll: Double, pickRoll: Double) -> EncounterFlavor {
        var threshold = 0.0

        for event in ctx.events {
            if !event.featuredSpecies.isEmpty {
                let share = event.boostedTypes.isEmpty ? event.biasChance : event.biasChance / 2
                threshold += share
                if roll < threshold {
                    let species = event.featuredSpecies[index(pickRoll, event.featuredSpecies.count)]
                    return .species(species, note: event.name, shinyBoost: event.shinyBoost)
                }
            }
            if !event.boostedTypes.isEmpty {
                threshold += event.featuredSpecies.isEmpty ? event.biasChance : event.biasChance / 2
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

    /// Picks a species of `type` from the PokéAPI list, limited to the encounter pool.
    static func pickSpecies(from typeSpecies: [Int], pool: PokemonPool, roll: Double) -> Int? {
        let allowed = Set(pool.allowed)
        let candidates = typeSpecies.filter { allowed.contains($0) }
        guard !candidates.isEmpty else { return nil }
        return candidates[index(roll, candidates.count)]
    }

    private static func index(_ roll: Double, _ count: Int) -> Int {
        min(max(Int(roll * Double(count)), 0), max(0, count - 1))
    }
}
