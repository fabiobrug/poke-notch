//
//  StarterCatalog.swift
//  PokeNotch
//
//  Starter choices offered on first launch: the grass/fire/water trio of every
//  generation (I–IX), plus the fan-favorite partners Pikachu and Eevee.
//  IDs are PokéAPI Pokédex ids (== species id for these base forms).
//

import Foundation

nonisolated struct StarterOption: Identifiable, Sendable, Hashable {
    let id: Int
    let name: String
    /// 1...9 for a generation's trio; 0 for the special "Partners" group.
    let generation: Int
    var speciesID: Int { id }
}

nonisolated enum StarterCatalog {
    /// Special partners shown first.
    static let partners: [StarterOption] = [
        StarterOption(id: 25, name: "Pikachu", generation: 0),
        StarterOption(id: 133, name: "Eevee", generation: 0),
    ]

    /// Grass / Fire / Water trio for each generation.
    static let trios: [StarterOption] = [
        // Gen I
        StarterOption(id: 1, name: "Bulbasaur", generation: 1),
        StarterOption(id: 4, name: "Charmander", generation: 1),
        StarterOption(id: 7, name: "Squirtle", generation: 1),
        // Gen II
        StarterOption(id: 152, name: "Chikorita", generation: 2),
        StarterOption(id: 155, name: "Cyndaquil", generation: 2),
        StarterOption(id: 158, name: "Totodile", generation: 2),
        // Gen III
        StarterOption(id: 252, name: "Treecko", generation: 3),
        StarterOption(id: 255, name: "Torchic", generation: 3),
        StarterOption(id: 258, name: "Mudkip", generation: 3),
        // Gen IV
        StarterOption(id: 387, name: "Turtwig", generation: 4),
        StarterOption(id: 390, name: "Chimchar", generation: 4),
        StarterOption(id: 393, name: "Piplup", generation: 4),
        // Gen V
        StarterOption(id: 495, name: "Snivy", generation: 5),
        StarterOption(id: 498, name: "Tepig", generation: 5),
        StarterOption(id: 501, name: "Oshawott", generation: 5),
        // Gen VI
        StarterOption(id: 650, name: "Chespin", generation: 6),
        StarterOption(id: 653, name: "Fennekin", generation: 6),
        StarterOption(id: 656, name: "Froakie", generation: 6),
        // Gen VII
        StarterOption(id: 722, name: "Rowlet", generation: 7),
        StarterOption(id: 725, name: "Litten", generation: 7),
        StarterOption(id: 728, name: "Popplio", generation: 7),
        // Gen VIII
        StarterOption(id: 810, name: "Grookey", generation: 8),
        StarterOption(id: 813, name: "Scorbunny", generation: 8),
        StarterOption(id: 816, name: "Sobble", generation: 8),
        // Gen IX
        StarterOption(id: 906, name: "Sprigatito", generation: 9),
        StarterOption(id: 909, name: "Fuecoco", generation: 9),
        StarterOption(id: 912, name: "Quaxly", generation: 9),
    ]

    static let all: [StarterOption] = partners + trios

    static func option(id: Int) -> StarterOption? {
        all.first { $0.id == id }
    }

    /// Options grouped for display: "Partners" first, then Gen I…IX.
    static var sections: [StarterSection] {
        var result: [StarterSection] = [StarterSection(title: "Partners", generation: 0, options: partners)]
        let byGen = Dictionary(grouping: trios, by: \.generation)
        for gen in byGen.keys.sorted() {
            result.append(StarterSection(title: "Gen \(roman(gen))", generation: gen, options: byGen[gen] ?? []))
        }
        return result
    }

    private static func roman(_ n: Int) -> String {
        ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"][safe: n - 1] ?? "\(n)"
    }
}

nonisolated struct StarterSection: Identifiable, Sendable, Hashable {
    var id: Int { generation }
    let title: String
    let generation: Int
    let options: [StarterOption]
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
