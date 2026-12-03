//
//  KeyItems.swift
//  PokeNotch
//
//  The Bag's Key Items: what each one does and where it's found. Almost all of them
//  follow from what you've already done (badges, titles, raids, the Battle Tower), so
//  an older save gets the ones it has earned. Nectars and Drives are gifts from
//  trainers you beat. Pure; unit tested.
//

import Foundation

/// Where a Key Item comes from.
nonisolated enum KeyItemSource: Sendable, Equatable {
    /// Beating a Gym Leader (gym id).
    case gym(String)
    /// All eight badges of a region.
    case badges(GymRegion)
    /// Becoming Champion (0) or defending the title that many times.
    case title(GymRegion, defenses: Int)
    /// Winning this species' raid and catching it.
    case raid(Int)
    /// The best Battle Tower win streak.
    case tower(Int)
    /// Plates: one per Gym Leader's type.
    case plates
    /// Now and then, from these trainers (class ids) when you beat them.
    case trainers([String])
}

nonisolated struct KeyItem: Identifiable, Sendable, Equatable {
    /// PokéAPI item slug: "dna-splicers".
    let id: String
    let name: String
    /// What it does, in one sentence.
    let text: String
    let source: KeyItemSource
    /// Where to look for it.
    let hint: String
    /// SF Symbol while its picture isn't there.
    var symbol = "shippingbox.fill"
    /// The item sprite, when it isn't the item's own slug.
    var sprite: String? = nil

    var spriteSlug: String { sprite ?? id }
}

nonisolated enum KeyItems {
    static let all: [KeyItem] = [
        // Fusions
        KeyItem(id: "dna-splicers", name: "DNA Splicers",
                text: "Fuses Kyurem with Zekrom or Reshiram, and separates them.",
                source: .raid(646),
                hint: "Catch Kyurem after its raid. With Zekrom or Reshiram, the raid is in Battle, Raids.",
                symbol: "link"),
        KeyItem(id: "n-solarizer", name: "N-Solarizer",
                text: "Fuses Necrozma with Solgaleo, and separates them.",
                source: .raid(800),
                hint: "Catch Necrozma after its raid. With Solgaleo or Lunala, the raid is in Battle, Raids.",
                symbol: "sun.max.fill", sprite: "solganium-z--held"),
        KeyItem(id: "n-lunarizer", name: "N-Lunarizer",
                text: "Fuses Necrozma with Lunala, and separates them.",
                source: .raid(800),
                hint: "Catch Necrozma after its raid. With Solgaleo or Lunala, the raid is in Battle, Raids.",
                symbol: "moon.fill", sprite: "lunalium-z--held"),
        KeyItem(id: "reins-of-unity", name: "Reins of Unity",
                text: "Calyrex rides Glastrier or Spectrier, and gets off.",
                source: .raid(898),
                hint: "Catch Calyrex after its raid. With Glastrier or Spectrier, the raid is in Battle, Raids.",
                symbol: "link"),
        KeyItem(id: lightStone, name: "Light Stone",
                text: "Reshiram sleeps inside. It wakes up after three days of work.",
                source: .title(.unova, defenses: 1),
                hint: "Defend your Unova Champion title.",
                symbol: "circle.hexagongrid.fill"),
        // Form changes
        KeyItem(id: "gracidea", name: "Gracidea",
                text: "Shaymin changes to its Sky Forme.",
                source: .gym("sinnoh-gardenia"),
                hint: "Beat Gardenia, in Sinnoh.",
                symbol: "leaf.fill"),
        KeyItem(id: "rotom-catalog", name: "Rotom Catalog",
                text: "Rotom moves into a home appliance.",
                source: .badges(.galar),
                hint: "Earn the eight Galar badges.",
                symbol: "book.closed.fill"),
        KeyItem(id: "reveal-glass", name: "Reveal Glass",
                text: "Tornadus, Thundurus, Landorus and Enamorus change Forme.",
                source: .badges(.unova),
                hint: "Earn the eight Unova badges.",
                symbol: "circle.lefthalf.filled"),
        KeyItem(id: "griseous-core", name: "Griseous Core",
                text: "Giratina changes to its Origin Forme.",
                source: .title(.sinnoh, defenses: 0),
                hint: "Become the Sinnoh Champion.",
                symbol: "diamond.fill"),
        KeyItem(id: "adamant-crystal", name: "Adamant Crystal",
                text: "Dialga changes to its Origin Forme.",
                source: .title(.sinnoh, defenses: 1),
                hint: "Defend your Sinnoh Champion title.",
                symbol: "diamond.fill"),
        KeyItem(id: "lustrous-globe", name: "Lustrous Globe",
                text: "Palkia changes to its Origin Forme.",
                source: .title(.sinnoh, defenses: 2),
                hint: "Defend your Sinnoh Champion title twice.",
                symbol: "circle.fill"),
        KeyItem(id: "meteorite", name: "Meteorite",
                text: "Deoxys changes Forme.",
                source: .title(.hoenn, defenses: 0),
                hint: "Become the Hoenn Champion.",
                symbol: "sparkle"),
        KeyItem(id: "zygarde-cube", name: "Zygarde Cube",
                text: "Zygarde changes between its 50% and 10% Formes.",
                source: .title(.kalos, defenses: 0),
                hint: "Become the Kalos Champion.",
                symbol: "cube.fill"),
        KeyItem(id: "rusted-sword", name: "Rusted Sword",
                text: "Zacian becomes the Crowned Sword.",
                source: .title(.galar, defenses: 0),
                hint: "Become the Galar Champion.",
                symbol: "bolt.horizontal.fill"),
        KeyItem(id: "rusted-shield", name: "Rusted Shield",
                text: "Zamazenta becomes the Crowned Shield.",
                source: .title(.galar, defenses: 1),
                hint: "Defend your Galar Champion title.",
                symbol: "shield.fill"),
        KeyItem(id: "wellspring-mask", name: "Wellspring Mask",
                text: "Ogerpon becomes a Water type.",
                source: .title(.paldea, defenses: 0),
                hint: "Become the Paldea Champion.",
                symbol: "theatermasks.fill"),
        KeyItem(id: "hearthflame-mask", name: "Hearthflame Mask",
                text: "Ogerpon becomes a Fire type.",
                source: .title(.paldea, defenses: 1),
                hint: "Defend your Paldea Champion title.",
                symbol: "theatermasks.fill"),
        KeyItem(id: "cornerstone-mask", name: "Cornerstone Mask",
                text: "Ogerpon becomes a Rock type.",
                source: .title(.paldea, defenses: 2),
                hint: "Defend your Paldea Champion title twice.",
                symbol: "theatermasks.fill"),
        KeyItem(id: "prison-bottle", name: "Prison Bottle",
                text: "Hoopa is unbound.",
                source: .tower(14),
                hint: "Win 14 battles in a row in the Battle Tower.",
                symbol: "flask.fill"),
        KeyItem(id: "plates", name: "Plates",
                text: "Arceus takes the Plate's type.",
                source: .plates,
                hint: "Every Gym Leader you beat gives you the Plate of their type.",
                symbol: "square.stack.fill", sprite: "flame-plate"),
        KeyItem(id: "memories", name: "Memories",
                text: "Silvally takes the Memory's type.",
                source: .tower(7),
                hint: "Win 7 battles in a row in the Battle Tower.",
                symbol: "opticaldisc.fill", sprite: "fire-memory"),
        // Gifts from trainers
        KeyItem(id: "red-nectar", name: "Red Nectar", text: "Oricorio goes back to its Baile Style.",
                source: .trainers(flowerTrainers), hint: nectarHint, symbol: "drop.fill"),
        KeyItem(id: "yellow-nectar", name: "Yellow Nectar", text: "Oricorio changes to its Pom-Pom Style.",
                source: .trainers(flowerTrainers), hint: nectarHint, symbol: "drop.fill"),
        KeyItem(id: "pink-nectar", name: "Pink Nectar", text: "Oricorio changes to its Pa'u Style.",
                source: .trainers(flowerTrainers), hint: nectarHint, symbol: "drop.fill"),
        KeyItem(id: "purple-nectar", name: "Purple Nectar", text: "Oricorio changes to its Sensu Style.",
                source: .trainers(flowerTrainers), hint: nectarHint, symbol: "drop.fill"),
        KeyItem(id: "burn-drive", name: "Burn Drive", text: "Genesect's Techno Blast becomes a Fire move.",
                source: .trainers(["scientist"]), hint: driveHint, symbol: "memorychip.fill"),
        KeyItem(id: "chill-drive", name: "Chill Drive", text: "Genesect's Techno Blast becomes an Ice move.",
                source: .trainers(["scientist"]), hint: driveHint, symbol: "memorychip.fill"),
        KeyItem(id: "douse-drive", name: "Douse Drive", text: "Genesect's Techno Blast becomes a Water move.",
                source: .trainers(["scientist"]), hint: driveHint, symbol: "memorychip.fill"),
        KeyItem(id: "shock-drive", name: "Shock Drive", text: "Genesect's Techno Blast becomes an Electric move.",
                source: .trainers(["scientist"]), hint: driveHint, symbol: "memorychip.fill"),
    ]

    static let lightStone = "light-stone"
    private static let flowerTrainers = ["lass", "lady", "breeder-f"]
    private static let nectarHint = "Lasses, Ladies and Breeders sometimes give you one when you beat them."
    private static let driveHint = "Scientists sometimes give you one when you beat them."

    static func item(_ id: String) -> KeyItem? { byID[id] }
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// How often a trainer who carries one of these hands it over.
    static let giftChance = 0.4

    /// The Plate of each type.
    static let plateNames: [String: String] = [
        "fire": "flame", "water": "splash", "electric": "zap", "grass": "meadow", "ice": "icicle",
        "fighting": "fist", "poison": "toxic", "ground": "earth", "flying": "sky", "psychic": "mind",
        "bug": "insect", "rock": "stone", "ghost": "spooky", "dragon": "draco", "dark": "dread",
        "steel": "iron", "fairy": "pixie",
    ]
}

/// What you've done so far, as far as Key Items care.
nonisolated struct BagProgress: Sendable, Equatable {
    var badges: Set<String> = []
    var champions: Set<String> = []
    /// Times each region's League was won (region → wins).
    var titles: [String: Int] = [:]
    var caught: Set<Int> = []
    /// Raid bosses beaten.
    var raidsWon: Set<Int> = []
    var towerBest = 0

    init() {}
    init(_ state: GameExtrasState) {
        badges = state.badges
        champions = state.champions
        for entry in state.hallOfFame { titles[entry.region, default: 0] += 1 }
        caught = state.caughtSpecies
        raidsWon = state.bag.raidsWon
        towerBest = state.tower.best
    }

    /// Titles defended in a region (nil when you're not its Champion).
    func defenses(_ region: GymRegion) -> Int? {
        guard champions.contains(region.rawValue) else { return nil }
        return max(0, (titles[region.rawValue] ?? 1) - 1)
    }

    /// The Plates you have: the types of the Gym Leaders you beat.
    var plateTypes: Set<String> {
        Set(GymCatalog.all.filter { badges.contains($0.id) && KeyItems.plateNames[$0.type] != nil }.map(\.type))
    }

    /// Whether you've done what this item asks for. Gifts are never earned this way.
    func earned(_ item: KeyItem) -> Bool {
        switch item.source {
        case .gym(let id): badges.contains(id)
        case .badges(let region): GymCatalog.gyms(in: region).allSatisfy { badges.contains($0.id) }
        case .title(let region, let needed): (defenses(region) ?? -1) >= needed
        case .raid(let species): raidsWon.contains(species) && caught.contains(species)
        case .tower(let streak): towerBest >= streak
        case .plates: !plateTypes.isEmpty
        case .trainers: false
        }
    }

    /// Items earned and not in the Bag yet.
    func newItems(have: Set<String>) -> [KeyItem] {
        KeyItems.all.filter { !have.contains($0.id) && earned($0) }
    }

    /// The gift a beaten trainer may hand over: one you don't have yet.
    /// `rolls` are in [0, 1).
    static func gift(from trainer: String, have: Set<String>, chanceRoll: Double, pickRoll: Double) -> KeyItem? {
        guard chanceRoll < KeyItems.giftChance else { return nil }
        let missing = KeyItems.all.filter {
            guard case .trainers(let classes) = $0.source else { return false }
            return classes.contains(trainer) && !have.contains($0.id)
        }
        guard !missing.isEmpty else { return nil }
        return missing[min(missing.count - 1, max(0, Int(pickRoll * Double(missing.count))))]
    }
}

// MARK: - Special raids

/// Raids that open with a Pokémon you have: the other half of a fusion.
nonisolated struct SpecialRaid: Identifiable, Sendable, Equatable {
    let speciesID: Int
    let name: String
    /// Any of these opens it.
    let needs: [Int]
    let items: [String]
    /// What the raid screen says.
    let line: String
    var id: Int { speciesID }
    static let stars = 5

    static let all = [
        SpecialRaid(speciesID: 646, name: "Kyurem", needs: [643, 644], items: ["dna-splicers"],
                    line: "Kyurem felt the power of your dragon."),
        SpecialRaid(speciesID: 800, name: "Necrozma", needs: [791, 792], items: ["n-solarizer", "n-lunarizer"],
                    line: "Necrozma came for the light it lost."),
        SpecialRaid(speciesID: 898, name: "Calyrex", needs: [896, 897], items: ["reins-of-unity"],
                    line: "Calyrex is looking for its horse."),
    ]

    /// Open while you have its other half and still lack the boss or its item.
    static func open(owned: Set<Int>, items: Set<String>) -> [SpecialRaid] {
        all.filter { raid in
            raid.needs.contains(where: owned.contains)
                && (!owned.contains(raid.speciesID) || !raid.items.allSatisfy(items.contains))
        }
    }
}

// MARK: - Light Stone

nonisolated enum LightStoneRules {
    static let reshiram = 643
    static let days = 3
    static let charactersPerDay = 1_000

    /// A day of work: enough typing, or a commit.
    static func counts(characters: Int, commits: Int) -> Bool { characters >= charactersPerDay || commits >= 1 }
}

// MARK: - Saved state

nonisolated struct BagState: Codable, Sendable, Equatable {
    /// Key Items found (slug → when).
    var items: [String: Date] = [:]
    /// Items spent for good (the Light Stone once Reshiram wakes).
    var used: Set<String> = []
    /// Fused Pokémon (uuid) → the one inside (uuid).
    var fusions: [String: String] = [:]
    /// The form of Pokémon whose forms share an id (uuid → "arceus-fire").
    var forms: [String: String] = [:]
    /// Raid bosses beaten.
    var raidsWon: Set<Int> = []
    /// Items you haven't looked at yet.
    var unseen: Set<String> = []
    /// The saved move lists were looked up again for the forms' moves.
    var movesChecked = false

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = c.value(.items, or: [:])
        used = c.value(.used, or: [])
        fusions = c.value(.fusions, or: [:])
        forms = c.value(.forms, or: [:])
        raidsWon = c.value(.raidsWon, or: [])
        unseen = c.value(.unseen, or: [])
        movesChecked = c.value(.movesChecked, or: false)
    }

    var have: Set<String> { Set(items.keys) }

    /// The Pokémon inside others. One only counts while its host is here and fused, so
    /// a record gone wrong brings the Pokémon back instead of losing it.
    /// `hosts`: uuid → PokéAPI pokemon id of everyone in the save.
    func stored(hosts: [String: Int]) -> Set<String> {
        Set(fusions.filter { host, partner in
            guard host != partner, let pokemonID = hosts[host] else { return false }
            return ItemForms.form(pokemonID: pokemonID)?.isFusion == true
        }.values)
    }
}
