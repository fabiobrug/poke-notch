//
//  EvolutionGraphTests.swift
//  PokeNotchTests
//

import Foundation
import Testing
@testable import PokeNotch

private func graph(_ json: String) throws -> EvolutionGraph {
    let dto = try JSONDecoder().decode(EvolutionChainDTO.self, from: Data(json.utf8))
    return EvolutionGraph(chain: dto)
}

struct EvolutionGraphTests {
    @Test func linearChainStagesAndLevels() throws {
        let g = try graph(PokeAPIFixtures.bulbasaurChain)

        #expect(g.nodes.count == 3)
        #expect(g.node(forSpeciesName: "bulbasaur")?.stage == 0)
        #expect(g.node(forSpeciesName: "ivysaur")?.stage == 1)
        #expect(g.node(forSpeciesName: "venusaur")?.stage == 2)

        let fromBulba = g.options(fromSpeciesName: "bulbasaur")
        #expect(fromBulba.count == 1)
        #expect(fromBulba.first?.toSpeciesName == "ivysaur")
        #expect(fromBulba.first?.minLevel == 16)
        #expect(fromBulba.first?.trigger == "level-up")

        #expect(g.options(fromSpeciesName: "ivysaur").first?.minLevel == 32)
        #expect(g.isFinalForm(speciesName: "venusaur"))
        #expect(!g.isFinalForm(speciesName: "bulbasaur"))
    }

    @Test func branchingChain() throws {
        let g = try graph(PokeAPIFixtures.eeveeChain)

        let options = g.options(fromSpeciesName: "eevee")
        #expect(options.count == 3)
        let names = Set(options.map(\.toSpeciesName))
        #expect(names == ["vaporeon", "jolteon", "flareon"])
        #expect(options.allSatisfy { $0.requiresItem })
        #expect(options.allSatisfy { $0.minLevel == nil })
        #expect(g.node(forSpeciesID: 133)?.speciesName == "eevee")
    }

    @Test func noEvolution() throws {
        let g = try graph(PokeAPIFixtures.taurosChain)
        #expect(g.nodes.count == 1)
        #expect(g.options(fromSpeciesName: "tauros").isEmpty)
        #expect(g.isFinalForm(speciesName: "tauros"))
    }
}
