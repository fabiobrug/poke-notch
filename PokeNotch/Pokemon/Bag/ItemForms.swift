//
//  ItemForms.swift
//  PokeNotch
//
//  The forms a Key Item gives, as in the games: fusions (Kyurem and Zekrom with the
//  DNA Splicers), form changes (Giratina with the Griseous Core, Rotom with its
//  Catalog…) and type changes (Arceus and its Plates, Silvally and its Memories).
//
//  Most are PokéAPI varieties with their own pokemon id (≥ 10000), types, stats and
//  moves. Arceus, Silvally and Genesect keep the same id in every form: theirs is
//  remembered by name (BagState.forms), with its own sprite.
//
//  Forms that only exist inside a battle (Ultra Necrozma, Zygarde's Complete Forme)
//  or that don't come from an item (Keldeo, Meloetta, Furfrou) aren't here.
//  Pure; unit tested.
//

import Foundation

nonisolated struct ItemForm: Identifiable, Sendable, Equatable {
    /// PokéAPI slug: "kyurem-black".
    let id: String
    let speciesID: Int
    /// 10022; the species' own id when every form shares it (Arceus).
    let pokemonID: Int
    /// What the Pokémon is called in it: "Black Kyurem".
    let name: String
    /// The choice in the Bag: "Heat", "Origin Forme".
    let label: String
    /// The item that gives it.
    let item: String
    /// Fusions: the Pokémon that goes inside.
    var partner: Int? = nil
    /// Plates, Memories and Drives: its type.
    var type: String? = nil

    var isFusion: Bool { partner != nil }
    /// The same PokéAPI id as the species' other forms.
    var sharesID: Bool { pokemonID == speciesID }
}

nonisolated enum ItemForms {
    static let all: [ItemForm] = {
        func f(_ id: String, _ species: Int, _ pokemon: Int, _ name: String, _ label: String, _ item: String,
               with partner: Int? = nil) -> ItemForm {
            ItemForm(id: id, speciesID: species, pokemonID: pokemon, name: name, label: label, item: item, partner: partner)
        }
        var forms = [
            // Fusions
            f("kyurem-black", 646, 10022, "Black Kyurem", "Black Kyurem", "dna-splicers", with: 644),
            f("kyurem-white", 646, 10023, "White Kyurem", "White Kyurem", "dna-splicers", with: 643),
            f("necrozma-dusk", 800, 10155, "Dusk Mane Necrozma", "Dusk Mane", "n-solarizer", with: 791),
            f("necrozma-dawn", 800, 10156, "Dawn Wings Necrozma", "Dawn Wings", "n-lunarizer", with: 792),
            f("calyrex-ice", 898, 10193, "Ice Rider Calyrex", "Ice Rider", "reins-of-unity", with: 896),
            f("calyrex-shadow", 898, 10194, "Shadow Rider Calyrex", "Shadow Rider", "reins-of-unity", with: 897),
            // Form changes
            f("deoxys-attack", 386, 10001, "Attack Deoxys", "Attack", "meteorite"),
            f("deoxys-defense", 386, 10002, "Defense Deoxys", "Defense", "meteorite"),
            f("deoxys-speed", 386, 10003, "Speed Deoxys", "Speed", "meteorite"),
            f("rotom-heat", 479, 10008, "Heat Rotom", "Heat", "rotom-catalog"),
            f("rotom-wash", 479, 10009, "Wash Rotom", "Wash", "rotom-catalog"),
            f("rotom-frost", 479, 10010, "Frost Rotom", "Frost", "rotom-catalog"),
            f("rotom-fan", 479, 10011, "Fan Rotom", "Fan", "rotom-catalog"),
            f("rotom-mow", 479, 10012, "Mow Rotom", "Mow", "rotom-catalog"),
            f("dialga-origin", 483, 10245, "Origin Dialga", "Origin Forme", "adamant-crystal"),
            f("palkia-origin", 484, 10246, "Origin Palkia", "Origin Forme", "lustrous-globe"),
            f("giratina-origin", 487, 10007, "Origin Giratina", "Origin Forme", "griseous-core"),
            f("shaymin-sky", 492, 10006, "Sky Shaymin", "Sky Forme", "gracidea"),
            f("tornadus-therian", 641, 10019, "Therian Tornadus", "Therian Forme", "reveal-glass"),
            f("thundurus-therian", 642, 10020, "Therian Thundurus", "Therian Forme", "reveal-glass"),
            f("landorus-therian", 645, 10021, "Therian Landorus", "Therian Forme", "reveal-glass"),
            f("enamorus-therian", 905, 10249, "Therian Enamorus", "Therian Forme", "reveal-glass"),
            f("zygarde-10", 718, 10181, "Zygarde 10%", "10% Forme", "zygarde-cube"),
            f("hoopa-unbound", 720, 10086, "Hoopa Unbound", "Unbound", "prison-bottle"),
            f("oricorio-pom-pom", 741, 10123, "Pom-Pom Oricorio", "Pom-Pom Style", "yellow-nectar"),
            f("oricorio-pau", 741, 10124, "Pa'u Oricorio", "Pa'u Style", "pink-nectar"),
            f("oricorio-sensu", 741, 10125, "Sensu Oricorio", "Sensu Style", "purple-nectar"),
            f("zacian-crowned", 888, 10188, "Crowned Zacian", "Crowned Sword", "rusted-sword"),
            f("zamazenta-crowned", 889, 10189, "Crowned Zamazenta", "Crowned Shield", "rusted-shield"),
            f("ogerpon-wellspring-mask", 1017, 10273, "Wellspring Ogerpon", "Put it on", "wellspring-mask"),
            f("ogerpon-hearthflame-mask", 1017, 10274, "Hearthflame Ogerpon", "Put it on", "hearthflame-mask"),
            f("ogerpon-cornerstone-mask", 1017, 10275, "Cornerstone Ogerpon", "Put it on", "cornerstone-mask"),
        ]
        // Type changes: one form per type, all with the species' own id.
        func typed(_ slug: String, _ species: Int, _ name: String, _ type: String, _ item: String) -> ItemForm {
            ItemForm(id: "\(slug)-\(type)", speciesID: species, pokemonID: species, name: name,
                     label: type.capitalized, item: item, type: type)
        }
        for type in TypeChart.allTypes where type != "normal" {
            forms.append(typed("arceus", 493, "Arceus", type, "plates"))
        }
        for type in TypeChart.allTypes where type != "normal" {
            forms.append(typed("silvally", 773, "Silvally", type, "memories"))
        }
        for (drive, type) in [("burn", "fire"), ("chill", "ice"), ("douse", "water"), ("shock", "electric")] {
            forms.append(ItemForm(id: "genesect-\(drive)", speciesID: 649, pokemonID: 649, name: "Genesect",
                                  label: "Give it", item: "\(drive)-drive", type: type))
        }
        return forms
    }()

    /// Nectars turn Oricorio into one style; the Red one is the style it started in.
    static let redNectar = "red-nectar"
    private static let oricorio = 741

    static func form(id: String) -> ItemForm? { all.first { $0.id == id } }

    /// The form with this PokéAPI id (nil for everyone's usual form).
    static func form(pokemonID: Int) -> ItemForm? {
        guard RegionalForms.isAlternateForm(pokemonID: pokemonID) else { return nil }
        return byPokemonID[pokemonID]
    }
    private static let byPokemonID = Dictionary(all.filter { !$0.sharesID }.map { ($0.pokemonID, $0) },
                                                uniquingKeysWith: { a, _ in a })

    /// Species that some Key Item changes.
    static let species: Set<Int> = Set(all.map(\.speciesID))

    /// The forms this item gives to this species.
    static func forms(of item: String, species: Int) -> [ItemForm] {
        all.filter { $0.item == item && $0.speciesID == species }
    }

    /// Who this item is for, in order.
    static func users(of item: String) -> [Int] {
        if item == redNectar { return [oricorio] }
        var seen = Set<Int>()
        return all.filter { $0.item == item }.map(\.speciesID).filter { seen.insert($0).inserted }
    }

    /// What this item can do to a Pokémon of `species` now in `current` (nil = its
    /// usual form): the forms it can take, and going back (`nil`) if the item made it
    /// what it is. `types`: the Plates you have (nil = all).
    static func choices(item: String, species: Int, current: ItemForm?, types: Set<String>? = nil) -> [ItemForm?] {
        if item == redNectar { return species == oricorio && current != nil ? [nil] : [] }
        // Fused: it has to be separated before anything else.
        if let current, current.isFusion { return current.item == item ? [nil] : [] }
        var result: [ItemForm?] = forms(of: item, species: species).filter { form in
            guard form != current else { return false }
            if item == "plates", let types, let type = form.type { return types.contains(type) }
            return true
        }
        if let current, current.item == item, !item.hasSuffix("-nectar") { result.append(nil) }
        return result
    }

    /// The sprite of a form that shares its species' id ("493-fire").
    static func spriteName(_ form: ItemForm) -> String {
        "\(form.speciesID)-\(form.id.split(separator: "-").last ?? "")"
    }
    static let spriteBase = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/"
}

// MARK: - Moves that come with a form

nonisolated enum FormMoves {
    /// Moves learned by changing form (PokéAPI's level-up lists leave them out).
    static let gained: [Int: [String]] = [
        10008: ["overheat"], 10009: ["hydro-pump"], 10010: ["blizzard"], 10011: ["air-slash"], 10012: ["leaf-storm"],
        10155: ["sunsteel-strike"], 10156: ["moongeist-beam"],
        10188: ["behemoth-blade"], 10189: ["behemoth-bash"],
    ]

    /// Moves whose type follows the Pokémon.
    private static let followsType: Set<String> = ["judgment", "multi-attack", "revelation-dance"]

    /// The move as this Pokémon uses it: Judgment takes Arceus's type, Ivy Cudgel the
    /// mask's, Techno Blast the Drive's; Photon Geyser uses the stronger attack.
    static func adapt(_ move: BattleMove, pokemonID: Int, types: [String], form: ItemForm? = nil) -> BattleMove {
        var type = move.type, physical = move.physical
        switch move.id {
        case let id where followsType.contains(id): type = types.first ?? type
        case "ivy-cudgel" where ItemForms.form(pokemonID: pokemonID)?.speciesID == 1017: type = types.last ?? type
        case "techno-blast": type = form?.type ?? type
        case "photon-geyser": physical = pokemonID == 10155
        default: return move
        }
        return BattleMove(id: move.id, type: type, power: move.power, physical: physical)
    }

    /// Pokémon whose saved move list is older than these moves: it's looked up again.
    static let relearn: Set<Int> = {
        var ids: Set<Int> = [493, 492, 10006, 638, 639, 640, 647, 10024, 649, 773, 791, 792,
                             10118, 10119, 10120, 10157,
                             681, 10026, 798, 1010]
        for form in ItemForms.all { ids.formUnion([form.speciesID, form.pokemonID]) }
        return ids
    }()
}
