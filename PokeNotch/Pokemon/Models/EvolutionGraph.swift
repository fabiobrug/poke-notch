//
//  EvolutionGraph.swift
//  PokeNotch
//
//  Flattens a PokéAPI evolution-chain tree (which is branching, e.g. Eevee) into
//  an addressable graph. Chains are species-level; regional forms pick their own
//  paths out of it (`options(fromSpeciesID:form:)`). Pure value logic — unit
//  tested without the network.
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
    /// The variety it becomes when that isn't the target species' default form
    /// ("ninetales-alola" for an Alolan Vulpix). Nil = the species' default form.
    var toFormName: String? = nil
    /// The regional form it MAY become instead (Pikachu → "raichu-alola"): the
    /// games do it by evolving in that region; PokeNotch gives it a chance.
    var regionalFormName: String? = nil
}

nonisolated struct EvolutionGraph: Sendable {
    struct Node: Sendable, Hashable {
        let speciesName: String
        let speciesID: Int?
        /// 0 = base form, 1 = first evolution, ...
        let stage: Int
        /// Options to evolve OUT of this node for its default form (empty for
        /// final forms). Regional forms: `options(fromSpeciesID:form:)`.
        let options: [EvolutionOption]
        /// Every child with all of its PokéAPI evolution details.
        let branches: [Branch]
    }

    /// One child species and every way the PokéAPI lists to evolve into it.
    struct Branch: Sendable, Hashable {
        let toSpeciesName: String
        let toSpeciesID: Int?
        let details: [EvolutionChainDTO.EvolutionDetail]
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
        let branches = link.evolvesTo.map {
            Branch(toSpeciesName: $0.species.name, toSpeciesID: $0.species.id, details: $0.evolutionDetails)
        }
        nodes.append(Node(
            speciesName: link.species.name,
            speciesID: link.species.id,
            stage: stage,
            options: options(for: branches, form: nil),
            branches: branches
        ))
        for child in link.evolvesTo {
            walk(link: child, stage: stage + 1, into: &nodes)
        }
    }

    /// The evolution options of one FORM of a species.
    ///
    /// A child carries the details describing how you evolve INTO it, often one
    /// per game. The PokéAPI marks form-specific paths with `required_pokemon_form`
    /// (Alolan Vulpix → Alolan Ninetales by Ice Stone; Galarian Meowth →
    /// Perrserker) and region-dependent ones with `region` (Pikachu → Alolan
    /// Raichu when evolved in Alola). So:
    ///  • a regional form (`form` = "vulpix-alola") follows only the details that
    ///    require it, into `evolved_pokemon_form` when given — no path, no evolution;
    ///  • any other form follows the remaining details, never into a regional form
    ///    (a normal Meowth can't become Perrserker or Alolan Persian);
    ///  • region-dependent details (Pikachu → Alolan Raichu in Alola) aren't a
    ///    path of their own: PokeNotch has no regions, so a default form gets them
    ///    as a chance (`regionalFormName`, see RegionalForms.evolvesRegionally).
    static func options(for branches: [Branch], form: String?) -> [EvolutionOption] {
        let regional = RegionalForms.isRegional(form)
        return branches.compactMap { branch -> EvolutionOption? in
            let applicable = branch.details.filter { detail in
                guard detail.region == nil else { return false }
                if regional { return detail.requiredPokemonForm?.name == form }
                return !RegionalForms.isRegional(detail.requiredPokemonForm?.name)
                    && !RegionalForms.isRegional(detail.evolvedPokemonForm?.name)
            }
            // A child listed without any details still evolves a default form
            // (synthesized level, as before); regional forms need an explicit path.
            guard !applicable.isEmpty || (branch.details.isEmpty && !regional) else { return nil }
            // Prefer the one PokeNotch can honour for real (friendship / time of
            // day / level), else the first.
            let detail = primaryDetail(applicable)
            let time = detail?.timeOfDay.flatMap { $0.isEmpty ? nil : $0 }
            let targetForm = regional
                ? (detail?.evolvedPokemonForm?.name ?? applicable.lazy.compactMap(\.evolvedPokemonForm?.name).first)
                : nil
            // A default form that the games evolve into a regional one somewhere.
            let regionalChance = regional ? nil : branch.details.lazy
                .filter { $0.region != nil && !RegionalForms.isRegional($0.requiredPokemonForm?.name) }
                .compactMap(\.evolvedPokemonForm?.name)
                .first(where: RegionalForms.isRegional)
            return EvolutionOption(
                toSpeciesName: branch.toSpeciesName,
                toSpeciesID: branch.toSpeciesID,
                minLevel: detail?.minLevel,
                trigger: detail?.trigger?.name,
                requiresItem: detail?.item != nil || detail?.heldItem != nil,
                minHappiness: detail?.minHappiness,
                timeOfDay: time,
                minAffection: detail?.minAffection,
                toFormName: targetForm,
                regionalFormName: regionalChance
            )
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

    /// Options for a specific form of a species (`form` = PokéAPI pokemon slug,
    /// e.g. "vulpix-alola"; nil = the default form).
    func options(fromSpeciesID id: Int, form: String?) -> [EvolutionOption] {
        guard let node = node(forSpeciesID: id) else { return [] }
        return form == nil ? node.options : Self.options(for: node.branches, form: form)
    }

    /// Whether a species is a final (non-evolving) form in this chain.
    func isFinalForm(speciesName name: String) -> Bool {
        node(forSpeciesName: name)?.options.isEmpty ?? true
    }
}
