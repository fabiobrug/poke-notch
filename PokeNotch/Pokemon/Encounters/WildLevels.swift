//
//  WildLevels.swift
//  PokeNotch
//
//  How strong a wild Pokémon is, and which ones can be met at that level:
//   • every encounter rolls a level in a range that follows your team (`band`);
//   • every species has a lowest level it can be met at (`minimumLevel`): the
//     level it evolves at here (EvolutionRuleResolver, so trades and stones count
//     as their converted levels), and a floor for strong Pokémon by base stat total;
//   • a species drawn above that is fitted down its line (`fitDown`: Salamence at
//     level 12 is a Bagon), and a first form far past its evolution may show up
//     evolved (`evolveUp`);
//   • legendaries wait for eight badges, raids open with badges and a title.
//  The facts come from SpeciesFactsData (generated from the PokéAPI), so this works
//  offline. Pure value logic — unit tested.
//

import Foundation

// MARK: - Species facts

/// What PokeNotch knows about one species without the network.
nonisolated struct SpeciesFact: Sendable, Equatable {
    let id: Int
    /// The species it evolves from (0 = a first form).
    let parent: Int
    /// How it evolves from `parent` (nil for first forms), as EvolutionGraph reads it.
    let option: EvolutionOption?
    /// Base stat total of its default form.
    let baseStatTotal: Int
    /// The parent is a baby (Pichu, Riolu, Munchlax…).
    let babyParent: Bool
    /// Only this regional form of the parent evolves into it ("meowth-galar").
    let parentForm: String?
}

nonisolated enum SpeciesFacts {
    static let all: [Int: SpeciesFact] = parse(SpeciesFactsData.rows)

    /// Species → the species that evolve from it (any form).
    static let children: [Int: [Int]] = {
        var out: [Int: [Int]] = [:]
        for fact in all.values where fact.parent > 0 { out[fact.parent, default: []].append(fact.id) }
        return out.mapValues { $0.sorted() }
    }()

    static func fact(_ id: Int) -> SpeciesFact? { all[id] }

    static func parse(_ rows: String) -> [Int: SpeciesFact] {
        var out: [Int: SpeciesFact] = [:]
        for line in rows.split(separator: "\n") {
            let cols = line.split(separator: " ").map(String.init)
            guard cols.count >= 4, let id = Int(cols[0]), let parent = Int(cols[1]), let bst = Int(cols[3]) else { continue }
            let extra = cols.dropFirst(4)
            out[id] = SpeciesFact(id: id, parent: parent, option: option(code: cols[2], to: id),
                                  baseStatTotal: bst, babyParent: extra.contains("b"),
                                  parentForm: extra.first { $0 != "b" })
        }
        return out
    }

    /// "u50" level 50 · "uh" friendship · "t"/"tx" trade · "ix" item · "o" other ·
    /// "n" no details · "-" a first form (see scripts/make-species-facts.swift).
    static func option(code: String, to id: Int) -> EvolutionOption? {
        guard code != "-", let first = code.first else { return nil }
        let trigger: String? = switch first {
        case "u": "level-up"
        case "t": "trade"
        case "i": "use-item"
        case "o": "other"
        default: nil
        }
        let level = Int(code.filter(\.isNumber))
        return EvolutionOption(toSpeciesName: "", toSpeciesID: id, minLevel: level, trigger: trigger,
                               requiresItem: code.contains("x"), minHappiness: code.contains("h") ? 1 : nil)
    }
}

// MARK: - The player's progress

/// What the wild level rules look at.
nonisolated struct WildProgress: Sendable, Equatable {
    /// Your party's average level (the number trainers and the League use).
    var teamLevel: Int
    var badges: Int
    /// A Champion title in any region.
    var isChampion: Bool

    static let start = WildProgress(teamLevel: 1, badges: 0, isChampion: false)

    /// Wild legendaries (the 3% chance, the 10,000 EXP benchmarks, legendary rewards).
    var legendariesUnlocked: Bool { badges >= WildLevels.legendaryBadges || isChampion }
}

/// Which level range an encounter rolls in.
nonisolated enum WildEncounterKind: Sendable, Equatable {
    /// Milestone encounters: commits, typing, night, your repo's language, events.
    case common
    /// Earned ones: partner level milestones, the daily quests, the Tower's shiny.
    case reward
    /// Wild legendaries.
    case legendary
}

// MARK: - The rules

nonisolated enum WildLevels {
    /// No wild Pokémon is above this: level 100 (and its prestige star) comes from training.
    static let maxLevel = 95
    /// Badges that wake the wild legendaries (one full region).
    static let legendaryBadges = 8
    /// Strong Pokémon can't be met below (base stat total − 450) ÷ 3.
    static let strengthBase = 450
    static let strengthDivisor = 3
    /// Rare lines are this likely compared to everyone else.
    static let rareWeight = 0.25
    /// A first form drawn past its evolution level shows up evolved this often (each step).
    static let evolveUpChance = 0.5

    /// The pseudo-legendary lines, the Ultra Beasts and the Paradox Pokémon.
    static let rare: Set<Int> = [
        147, 148, 149, 246, 247, 248, 371, 372, 373, 374, 375, 376, 443, 444, 445,
        633, 634, 635, 704, 705, 706, 782, 783, 784, 885, 886, 887, 996, 997, 998,
        793, 794, 795, 796, 797, 798, 799, 803, 804, 805, 806,
        984, 985, 986, 987, 988, 989, 990, 991, 992, 993, 994, 995, 1005, 1006,
    ]

    /// The resolver evolutions use, so a wild level never disagrees with one of yours.
    static let resolver = EvolutionRuleResolver()

    // MARK: Level ranges

    /// The levels an encounter of `kind` can have, for a team at `teamLevel`.
    static func band(_ kind: WildEncounterKind, teamLevel: Int) -> ClosedRange<Int> {
        let team = min(100, max(1, teamLevel))
        let low: Int, high: Int
        switch kind {
        case .common:
            low = max(2, Int(Double(team) * 0.7))
            high = max(5, team)
        case .reward:
            low = max(5, team)
            high = low + 3
        case .legendary:
            low = max(50, team - 5)
            high = low + 10
        }
        let top = min(maxLevel, high)
        return min(low, top)...top
    }

    static func band(_ kind: WildEncounterKind, progress: WildProgress) -> ClosedRange<Int> {
        band(kind, teamLevel: progress.teamLevel)
    }

    /// A level in `band` from a [0, 1) roll.
    static func level(in band: ClosedRange<Int>, roll: Double) -> Int {
        let span = band.upperBound - band.lowerBound + 1
        return band.lowerBound + min(max(Int(roll * Double(span)), 0), span - 1)
    }

    // MARK: Lowest level of a species

    /// The level it evolves at here, from its parent (nil for a first form, or when
    /// the parent is a baby: Pikachu is a first form). Friendship evolutions use
    /// the resolver's friendship level (25), since a wild bond has no level.
    static func evolutionLevel(_ id: Int) -> Int? {
        guard let fact = SpeciesFacts.fact(id), fact.parent > 0, !fact.babyParent, let option = fact.option else { return nil }
        let rule = resolver.resolve(option)
        return rule.minAffection != nil ? resolver.friendshipLevel : rule.requiredLevel
    }

    /// The floor for strong Pokémon (Lapras 28, a Paradox 46, Slaking 73). Not for
    /// legendaries, which have rules of their own.
    static func strengthFloor(_ id: Int) -> Int {
        guard !PokemonPool.legendaryIDs.contains(id), let fact = SpeciesFacts.fact(id) else { return 0 }
        return max(0, (fact.baseStatTotal - strengthBase) / strengthDivisor)
    }

    /// The lowest level `id` can be met at in the wild (never below its parent's).
    static func minimumLevel(_ id: Int) -> Int {
        minimumLevels[id] ?? 1
    }

    private static let minimumLevels: [Int: Int] = {
        var out: [Int: Int] = [:]
        func level(_ id: Int, depth: Int = 0) -> Int {
            if let known = out[id] { return known }
            guard depth < 10 else { return 1 }
            var value = max(1, evolutionLevel(id) ?? 1, strengthFloor(id))
            if let parent = SpeciesFacts.fact(id)?.parent, parent > 0 {
                value = max(value, level(parent, depth: depth + 1))
            }
            out[id] = value
            return value
        }
        for id in SpeciesFacts.all.keys { _ = level(id) }
        return out
    }()

    static func fits(_ id: Int, level: Int) -> Bool { minimumLevel(id) <= level }

    static func isRare(_ id: Int) -> Bool { rare.contains(id) }

    static func weight(_ id: Int) -> Double { isRare(id) ? rareWeight : 1 }

    // MARK: Moving along a line

    /// The species to meet at `level` when `id` is drawn: `id` itself if it fits,
    /// else down its line until one does (Salamence at 12 → Bagon). `region` is set
    /// when the line comes from a regional form, because only that form evolves
    /// this way (Perrserker at 10 → a Galarian Meowth; Obstagoon → a Galarian
    /// Linoone or Zigzagoon). Nil when nothing in the line fits, or the line leaves
    /// the species you play with.
    static func fitDown(_ id: Int, level: Int, lastSpeciesID: Int = 1025) -> (id: Int, region: RegionalForm?)? {
        var current = id
        var region: RegionalForm?
        for _ in 0..<10 {
            if fits(current, level: level) { return (current, region) }
            guard let fact = SpeciesFacts.fact(current), fact.parent > 0, fact.parent <= lastSpeciesID else { return nil }
            if let form = RegionalForms.region(ofForm: fact.parentForm) { region = form }
            current = fact.parent
        }
        return nil
    }

    /// A first form drawn past its evolution level: each step, `evolveUpChance` to
    /// show up evolved (Caterpie at 40 may be a Metapod or a Butterfree). Branches
    /// are picked among the ones that fit; `allowed` keeps the draw on theme (its
    /// type, the generations you play). `rolls` gives [0, 1) values.
    static func evolveUp(_ id: Int, level: Int, allowed: (Int) -> Bool, rolls: () -> Double) -> Int {
        var current = id
        for _ in 0..<3 {
            let next = (SpeciesFacts.children[current] ?? []).filter { child in
                SpeciesFacts.fact(child)?.parentForm == nil && fits(child, level: level)
                    && !PokemonPool.legendaryIDs.contains(child) && allowed(child)
            }
            guard !next.isEmpty, rolls() < evolveUpChance else { break }
            current = next[min(next.count - 1, Int(rolls() * Double(next.count)))]
        }
        return current
    }

    // MARK: Picking

    /// A species from `candidates` that fits `level`, rare lines at `rareWeight`.
    /// Nil when none fits.
    static func pick(from candidates: [Int], level: Int, roll: Double) -> Int? {
        let fitting = candidates.filter { fits($0, level: level) }
        guard !fitting.isEmpty else { return nil }
        let total = fitting.reduce(0) { $0 + weight($1) }
        var target = min(max(roll, 0), 0.999_999) * total
        for id in fitting {
            target -= weight(id)
            if target < 0 { return id }
        }
        return fitting.last
    }

    // MARK: Legendaries and raids

    /// The Champion's legendary comes at the level of the Champion you beat.
    static func championPrizeLevel(_ region: GymRegion) -> Int {
        let league = LeagueCatalog.all.first { $0.region == region }
        return min(maxLevel, league.map { $0.level(at: $0.finalStage) } ?? 60)
    }
}

// MARK: - Raids

nonisolated enum RaidLevels {
    /// The boss's level by stars.
    static func bossLevel(stars: Int) -> Int {
        [12, 20, 35, 50, 65][min(max(stars, 1), 5) - 1]
    }

    /// Badges each star needs (5★ needs a Champion title instead).
    static func requiredBadges(stars: Int) -> Int {
        [0, 1, 3, WildLevels.legendaryBadges, 0][min(max(stars, 1), 5) - 1]
    }

    static func needsChampion(stars: Int) -> Bool { stars >= 5 }

    /// Why a raid of `stars` is still closed, or nil when it's open. A Champion
    /// title opens every star, even after moving to a region with fewer badges.
    static func lockReason(stars: Int, progress: WildProgress) -> String? {
        if progress.isChampion { return nil }
        if needsChampion(stars: stars) { return "Needs a Champion title" }
        let need = requiredBadges(stars: stars)
        if progress.badges < need { return "Needs \(need) badge\(need == 1 ? "" : "s")" }
        return nil
    }
}
