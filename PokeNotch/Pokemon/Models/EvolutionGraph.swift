//
//  EvolutionGraph.swift
//  PokeNotch
//
//  Flattens a PokéAPI evolution-chain tree (which is branching, e.g. Eevee) into
//  an addressable graph. Pure value logic — unit tested without the network.
//

import Foundation

/// One possible evolution step out of a species.
nonisolated struct EvolutionOption: Sendable, Hashable {
    let toSpeciesName: String
    let toSpeciesID: Int?
    /// Level required by the original PokéAPI rule, when the trigger is level-up.
    let minLevel: Int?
    /// Raw PokéAPI trigger slug ("level-up", "trade", "use-item", ...), if present.
    let trigger: String?
    let requiresItem: Bool
    let minHappiness: Int?
    /// PokéAPI time_of_day ("day", "night", "dusk"; nil = any time).
    var timeOfDay: String? = nil
    /// PokéAPI min_affection (Sylveon-style), treated like friendship.
    var minAffection: Int? = nil
}

nonisolated struct EvolutionGraph: Sendable {
    struct Node: Sendable, Hashable {
        let speciesName: String
        let speciesID: Int?
        /// 0 = base form, 1 = first evolution, ...
        let stage: Int
        /// Options to evolve OUT of this node (empty for final forms).
        let options: [EvolutionOption]
    }

    let chainID: Int
    let nodes: [Node]

    init(chain: EvolutionChainDTO) {
        self.chainID = chain.id
        var collected: [Node] = []
        Self.walk(link: chain.chain, stage: 0, into: &collected)
        self.nodes = collected
    }

    private static func walk(link: EvolutionChainDTO.ChainLink, stage: Int, into nodes: inout [Node]) {
        let options: [EvolutionOption] = link.evolvesTo.map { child in
            // A child carries the details describing how you evolve INTO it. PokéAPI
            // may list several entries (one per game); prefer the one PokeNotch can
            // honour for real (friendship / time of day / level), else the first.
            let detail = primaryDetail(child.evolutionDetails)
            let time = detail?.timeOfDay.flatMap { $0.isEmpty ? nil : $0 }
            return EvolutionOption(
                toSpeciesName: child.species.name,
                toSpeciesID: child.species.id,
                minLevel: detail?.minLevel,
                trigger: detail?.trigger?.name,
                requiresItem: detail?.item != nil || detail?.heldItem != nil,
                minHappiness: detail?.minHappiness,
                timeOfDay: time,
                minAffection: detail?.minAffection
            )
        }
        nodes.append(Node(
            speciesName: link.species.name,
            speciesID: link.species.id,
            stage: stage,
            options: options
        ))
        for child in link.evolvesTo {
            walk(link: child, stage: stage + 1, into: &nodes)
        }
    }

    /// The detail entry PokeNotch should follow for one evolution.
    static func primaryDetail(_ details: [EvolutionChainDTO.EvolutionDetail]) -> EvolutionChainDTO.EvolutionDetail? {
        let levelUp = details.filter { $0.trigger?.name == "level-up" }
        if let bond = levelUp.first(where: { $0.minHappiness != nil || $0.minAffection != nil }) { return bond }
        if let leveled = levelUp.first(where: { ($0.minLevel ?? 0) > 0 }) { return leveled }
        return details.first
    }

    func node(forSpeciesName name: String) -> Node? {
        nodes.first { $0.speciesName == name }
    }

    func node(forSpeciesID id: Int) -> Node? {
        nodes.first { $0.speciesID == id }
    }

    /// Evolution options directly reachable from a species (branching supported).
    func options(fromSpeciesName name: String) -> [EvolutionOption] {
        node(forSpeciesName: name)?.options ?? []
    }

    func options(fromSpeciesID id: Int) -> [EvolutionOption] {
        node(forSpeciesID: id)?.options ?? []
    }

    /// Whether a species is a final (non-evolving) form in this chain.
    func isFinalForm(speciesName name: String) -> Bool {
        node(forSpeciesName: name)?.options.isEmpty ?? true
    }
}
