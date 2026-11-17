//
//  GameExtras+Features.swift
//  PokeNotch
//
//  Side-state for the newer features (bond, nursery/eggs, Pokédex, GitHub extras,
//  Battle Tower, Mega Evolution, trainer-card log). Lives in extras.json like the
//  rest of the perks, so none of it forces a SwiftData migration.
//
//  Every struct decodes TOLERANTLY (each key optional) so adding a field later
//  never resets a save.
//

import Foundation

extension KeyedDecodingContainer {
    /// Decodes `key` if present and valid, else returns `fallback` (never throws).
    nonisolated func value<T: Decodable>(_ key: Key, or fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}

/// "yyyy-MM-dd" day keys in the user's calendar (stable, human-readable).
nonisolated enum DayKey {
    static func string(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

// MARK: - Bond (friendship)

nonisolated struct BondState: Codable, Sendable, Equatable {
    /// Affection per Pokémon (0…255). Missing → BondRules.legacyAffection(level:).
    var affection: [UUID: Int] = [:]
    var petDay = ""
    var petsToday = 0
    /// Active minutes accrued by the current partner toward the next +1.
    var partnerMinutes = 0
    var timeGainDay = ""
    var timeGainToday = 0

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        affection = c.value(.affection, or: [:])
        petDay = c.value(.petDay, or: "")
        petsToday = c.value(.petsToday, or: 0)
        partnerMinutes = c.value(.partnerMinutes, or: 0)
        timeGainDay = c.value(.timeGainDay, or: "")
        timeGainToday = c.value(.timeGainToday, or: 0)
    }
}

// MARK: - Nursery (Day Care + eggs)

nonisolated struct Egg: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var speciesID: Int
    /// Characters typed needed to hatch (egg cycles × BreedingRules.charactersPerCycle).
    var stepsNeeded: Int
    var steps = 0
    var isShiny = false
    var receivedAt = Date()
    /// "daycare", "mystery".
    var origin = "daycare"

    var progress: Double { Double(min(steps, stepsNeeded)) / Double(max(1, stepsNeeded)) }
    var isReady: Bool { steps >= stepsNeeded }

    init(speciesID: Int, stepsNeeded: Int, isShiny: Bool = false, origin: String = "daycare", receivedAt: Date = Date()) {
        self.speciesID = speciesID
        self.stepsNeeded = stepsNeeded
        self.isShiny = isShiny
        self.origin = origin
        self.receivedAt = receivedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, or: UUID())
        speciesID = c.value(.speciesID, or: 1)
        stepsNeeded = c.value(.stepsNeeded, or: 2560)
        steps = c.value(.steps, or: 0)
        isShiny = c.value(.isShiny, or: false)
        receivedAt = c.value(.receivedAt, or: Date())
        origin = c.value(.origin, or: "daycare")
    }
}

/// Cached result of checking the Day Care pair (computed from PokéAPI egg groups).
nonisolated struct DayCarePairing: Codable, Sendable, Equatable {
    var pair: [UUID]
    var compatible: Bool
    /// Species the egg will hatch into (base of the evolution chain).
    var eggSpeciesID: Int?
    /// Characters typed per egg (lower = the two get along better).
    var charactersPerEgg: Int
    /// "The two seem to get along very well." etc. (game voice)
    var message: String
    var eggCycles: Int
}

nonisolated struct NurseryState: Codable, Sendable, Equatable {
    var dayCare: [UUID] = []
    var pairing: DayCarePairing?
    /// Characters typed toward the next Day Care egg.
    var eggProgress = 0
    /// Lifetime characters at the last nursery tick (progress is measured by delta).
    var charMark: Int?
    var eggs: [Egg] = []
    var hatchedTotal = 0
    /// Day (DayKey) the last streak Mystery Egg was delivered.
    var mysteryEggDay = ""

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dayCare = c.value(.dayCare, or: [])
        pairing = c.value(.pairing, or: nil)
        eggProgress = c.value(.eggProgress, or: 0)
        charMark = c.value(.charMark, or: nil)
        eggs = c.value(.eggs, or: [])
        hatchedTotal = c.value(.hatchedTotal, or: 0)
        mysteryEggDay = c.value(.mysteryEggDay, or: "")
    }
}

// MARK: - GitHub beyond commits

nonisolated struct GitHubPlusState: Codable, Sendable, Equatable {
    /// Keys like "pr:123456", "review:123456", "issue:123456" (GitHub item ids).
    var processed: Set<String> = []
    /// "owner/repo" → primary language ("" = unknown / none).
    var repoLanguages: [String: String] = [:]
    /// Repo of the most recent counted commit (drives the commit-encounter habitat).
    var lastRepo: String?
    var prsMerged = 0
    var reviews = 0
    var issuesClosed = 0

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        processed = c.value(.processed, or: [])
        repoLanguages = c.value(.repoLanguages, or: [:])
        lastRepo = c.value(.lastRepo, or: nil)
        prsMerged = c.value(.prsMerged, or: 0)
        reviews = c.value(.reviews, or: 0)
        issuesClosed = c.value(.issuesClosed, or: 0)
    }
}

// MARK: - Activity log (Trainer Card)

nonisolated struct DayLog: Codable, Sendable, Equatable {
    var catches = 0
    var hatches = 0
    var prsMerged = 0
    var reviews = 0
    var issuesClosed = 0
    var battlesWon = 0
    var megaEvolutions = 0
    var meetingMinutes = 0

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        catches = c.value(.catches, or: 0)
        hatches = c.value(.hatches, or: 0)
        prsMerged = c.value(.prsMerged, or: 0)
        reviews = c.value(.reviews, or: 0)
        issuesClosed = c.value(.issuesClosed, or: 0)
        battlesWon = c.value(.battlesWon, or: 0)
        megaEvolutions = c.value(.megaEvolutions, or: 0)
        meetingMinutes = c.value(.meetingMinutes, or: 0)
    }

    static func + (a: DayLog, b: DayLog) -> DayLog {
        var r = DayLog()
        r.catches = a.catches + b.catches
        r.hatches = a.hatches + b.hatches
        r.prsMerged = a.prsMerged + b.prsMerged
        r.reviews = a.reviews + b.reviews
        r.issuesClosed = a.issuesClosed + b.issuesClosed
        r.battlesWon = a.battlesWon + b.battlesWon
        r.megaEvolutions = a.megaEvolutions + b.megaEvolutions
        r.meetingMinutes = a.meetingMinutes + b.meetingMinutes
        return r
    }
}

// MARK: - Battle Tower

nonisolated struct TowerState: Codable, Sendable, Equatable {
    var streak = 0
    var best = 0
    var totalWins = 0
    var setsCleared = 0

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        streak = c.value(.streak, or: 0)
        best = c.value(.best, or: 0)
        totalWins = c.value(.totalWins, or: 0)
        setsCleared = c.value(.setsCleared, or: 0)
    }
}

// MARK: - Mega Evolution

/// A Mega (or Primal) form, read from PokéAPI's species varieties.
nonisolated struct MegaForm: Codable, Sendable, Equatable, Identifiable {
    var id: String { formName }
    /// PokéAPI pokemon slug, e.g. "charizard-mega-x".
    var formName: String
    /// PokéAPI pokemon id of the form (e.g. 10034).
    var pokemonID: Int
    var displayName: String
    var types: [String]
    var stats: BaseStats
    var spritePath: String?
    var shinySpritePath: String?
    /// "Charizardite X", "Red Orb"…
    var stoneName: String
    /// PokéAPI item slug for the stone art ("charizardite-x"), when known.
    var stoneSlug: String?
    var isPrimal: Bool { formName.hasSuffix("-primal") }
}

nonisolated struct ActiveMega: Codable, Sendable, Equatable {
    var pokemonUUID: UUID
    var formName: String
    var startedAt: Date
    var endsAt: Date
}

nonisolated struct MegaState: Codable, Sendable, Equatable {
    var hasRing = false
    /// Owned stones, by the form they unlock ("charizard-mega-x").
    var stones: Set<String> = []
    /// Which of its stones a Pokémon holds when it has more than one (X/Y).
    var held: [UUID: String] = [:]
    /// Mega Gauge 0…1, filled by focused work.
    var gauge = 0.0
    var charMark: Int?
    var commitMark: Int?
    var active: ActiveMega?
    /// Completed Mega Surges per Pokémon (drives its Mega Level).
    var surges: [UUID: Int] = [:]
    /// PokéAPI cache: species id → its mega forms ([] = none).
    var forms: [Int: [MegaForm]] = [:]

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hasRing = c.value(.hasRing, or: false)
        stones = c.value(.stones, or: [])
        held = c.value(.held, or: [:])
        gauge = c.value(.gauge, or: 0)
        charMark = c.value(.charMark, or: nil)
        commitMark = c.value(.commitMark, or: nil)
        active = c.value(.active, or: nil)
        surges = c.value(.surges, or: [:])
        forms = c.value(.forms, or: [:])
    }
}
