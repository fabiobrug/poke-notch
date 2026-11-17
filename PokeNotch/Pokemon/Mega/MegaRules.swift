//
//  MegaRules.swift
//  PokeNotch
//
//  MEGA EVOLUTION — PokeNotch's take, built on the games' three ingredients:
//
//   1. The MEGA RING (Key Stone): yours once you hold 8 Gym Badges.
//   2. The MEGA STONE: one per Mega form (Charizardite X, Lucarionite…). Earned by
//      defeating MEGA RAIDS (the boss drops its stone), on Battle Tower win streaks,
//      from Korrina (Kalos) — and a partner that reaches max friendship may find its own.
//   3. The BOND: Mega Evolution only answers a Pokémon that truly trusts you
//      (friendship ≥ 200, four hearts).
//
//  Then productivity powers it. The MEGA GAUGE fills with focused work (typing,
//  commits, merged PRs). When it's full your partner can MEGA EVOLVE for a MEGA
//  SURGE: its Mega form in the notch, +25–35% XP, 1.5× raid damage, and wild
//  Pokémon of its types drawn in. Each surge raises its MEGA LEVEL (longer, stronger
//  surges). In battle it works like the games: once per battle, the first party
//  member holding its stone Mega Evolves when it takes the field.
//
//  Pure value logic — unit tested.
//

import Foundation

nonisolated enum MegaRules {
    static let ringBadges = 8

    /// Gauge fill rates: a full gauge ≈ a solid focused session.
    static let charactersToFill = 6_000.0
    static let commitFill = 0.2
    static let pullRequestFill = 0.35

    static let raidDamageBoost = 1.5

    static func ringUnlocked(badgeCount: Int) -> Bool { badgeCount >= ringBadges }

    static func fill(gauge: Double, characters: Int = 0, commits: Int = 0, pullRequests: Int = 0) -> Double {
        let added = Double(max(0, characters)) / charactersToFill
            + Double(max(0, commits)) * commitFill
            + Double(max(0, pullRequests)) * pullRequestFill
        return min(1, max(0, gauge) + added)
    }

    // MARK: Mega Level (per Pokémon)

    /// 1 = Base, 2 = High (7 surges), 3 = Max (30 surges).
    static func megaLevel(surges: Int) -> Int {
        switch surges {
        case ..<7: 1
        case ..<30: 2
        default: 3
        }
    }

    static func levelName(_ level: Int) -> String {
        switch level {
        case 1: "Base"
        case 2: "High"
        default: "Max"
        }
    }

    /// Surges still needed for the next Mega Level (nil at Max).
    static func surgesToNextLevel(surges: Int) -> Int? {
        switch megaLevel(surges: surges) {
        case 1: 7 - surges
        case 2: 30 - surges
        default: nil
        }
    }

    static func surgeDuration(level: Int) -> TimeInterval {
        switch level {
        case 1: 30 * 60
        case 2: 45 * 60
        default: 60 * 60
        }
    }

    static func xpBonus(level: Int) -> Double {
        switch level {
        case 1: 0.25
        case 2: 0.30
        default: 0.35
        }
    }

    // MARK: Eligibility

    enum Block: Equatable {
        case noRing, noForm, noStone(String), weakBond(Int), gaugeNotFull(Double), alreadyActive

        var message: String {
            switch self {
            case .noRing: "Earn 8 Gym Badges to get the Mega Ring."
            case .noForm: "This Pokémon can't Mega Evolve."
            case .noStone(let stone): "Needs the \(stone)."
            case .weakBond(let affection): "Needs a stronger bond (\(BondRules.hearts(affection))/4 hearts)."
            case .gaugeNotFull(let gauge): "Mega Gauge \(Int((gauge * 100).rounded(.down)))%."
            case .alreadyActive: "A Mega Evolution is already active."
            }
        }
    }

    static func block(hasRing: Bool, form: MegaForm?, hasStone: Bool, affection: Int,
                      gauge: Double, active: Bool) -> Block? {
        guard hasRing else { return .noRing }
        guard let form else { return .noForm }
        guard hasStone else { return .noStone(form.stoneName) }
        guard affection >= BondRules.megaThreshold else { return .weakBond(affection) }
        guard !active else { return .alreadyActive }
        guard gauge >= 1 else { return .gaugeNotFull(gauge) }
        return nil
    }

    /// In battle only the ring, the stone and the bond matter (no gauge).
    static func canMegaInBattle(hasRing: Bool, hasStone: Bool, affection: Int) -> Bool {
        hasRing && hasStone && affection >= BondRules.megaThreshold
    }

    // MARK: Names & stones (from PokéAPI slugs)

    /// "x" for "charizard-mega-x", nil for "venusaur-mega" / "meowstic-male-mega".
    static func formLetter(_ form: String) -> String? {
        guard let range = form.range(of: "-mega-") else { return nil }
        let tail = form[range.upperBound...]
        return tail.count == 1 ? String(tail) : nil
    }

    static func displayName(form: String, speciesSlug: String, speciesName: String) -> String {
        if form.hasSuffix("-primal") { return "Primal \(speciesName)" }
        if let letter = formLetter(form) { return "Mega \(speciesName) \(letter.uppercased())" }
        return "Mega \(speciesName)"
    }

    /// The stone that unlocks `form`, matched against PokéAPI's mega-stones list by
    /// name (the stones are named after their Pokémon: "blastoise" → "blastoisinite").
    static func stone(forForm form: String, speciesSlug: String, stoneSlugs: [String]) -> (name: String, slug: String?) {
        switch form {
        case "kyogre-primal": return ("Blue Orb", "blue-orb")
        case "groudon-primal": return ("Red Orb", "red-orb")
        case "rayquaza-mega": return ("Dragon Ascent", nil)
        default: break
        }
        let letter = formLetter(form)
        let species = speciesSlug.lowercased().filter(\.isLetter)
        var best: (slug: String, score: Int)?
        for slug in stoneSlugs {
            let parts = slug.split(separator: "-")
            let stoneLetter = parts.count > 1 && parts.last?.count == 1 ? String(parts.last!) : nil
            guard stoneLetter == letter else { continue }
            let base = String(parts.first ?? "").filter(\.isLetter)
            let score = zip(species, base).prefix { $0 == $1 }.count
            if score >= 4, score > (best?.score ?? 0) { best = (slug, score) }
        }
        if let best { return (stoneDisplayName(best.slug), best.slug) }
        let fallback = speciesSlug.split(separator: "-").first.map { String($0).capitalized } ?? speciesSlug.capitalized
        return ("\(fallback)ite" + (letter.map { " \($0.uppercased())" } ?? ""), nil)
    }

    /// "charizardite-x" → "Charizardite X".
    static func stoneDisplayName(_ slug: String) -> String {
        slug.split(separator: "-").map { $0.count == 1 ? $0.uppercased() : $0.capitalized }.joined(separator: " ")
    }

    /// PokéAPI item sprite for a stone.
    static func stoneSpriteURL(_ slug: String) -> URL? {
        URL(string: "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/\(slug).png")
    }
}
